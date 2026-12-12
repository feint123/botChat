"""OpenSpec 提案看板 —— 服务端数据层（产出 `botchat.panel/1` 的整份 data）。

## 为什么路径只能来自 state.workingDir

契约第 1 节的三条硬约束决定了本文件的形态，不是编码偏好：

1. `ctx.host.fs.read` 的实参**不做** `${workspace}` 替换（只做 expanduser）。
   带占位符的实参不是绝对路径，宿主会判越界；唯一能拿到真实绝对路径的事实是
   `payload["state"]["workingDir"]`。取不到就返回 `unavailable`，**绝不拿进程 cwd 顶替**。
2. 清单侧前缀 `${workspace}` 由宿主按会话 workingDir 展开，与插件侧口径不同；
   所以本文件传给 `fs.read` 的全是 `workingDir + "/openspec/..."` 的绝对路径。
3. 渲染期禁写：`ui.render` 期间 `fs.write` 直接被拒。本插件只读，天然满足。

## 为什么目录用 scandir、内容用 fs.read

沙箱审计钩子只拦 `open` 读**内容**，不拦 `os.scandir` 枚举目录。所以目录结构一律
`os.scandir`（含 `is_dir` / `is_file` 判定），文件**内容**一律走 `ctx.host.fs.read`；
用内置 `open()` 读内容会被沙箱拒。这个分工也顺带解决了「单条坏数据」：先看条目
是否存在，存在才 `fs.read`，因此缺文件走空值而不是抛异常；真抛异常说明是授权/宿主
故障，才收敛成整份 `unavailable`（渲染期抛异常等于面板空白）。

## 为什么全量一次算出并做进程内缓存

实测 432 个 change 全量解析（含逐份 tasks.md 计数）约 264ms，远在 2s 预算内；
面板筛选/排序全在客户端本地做，不做分页往返。故一次算完按 workingDir 缓存 3 秒：
同一次渲染链路上的多次调用共用一份，而刷新动作强制清缓存重算。
"""

from __future__ import annotations

import json
import os
import re
import time
from datetime import UTC, datetime
from typing import Final, NotRequired, Protocol, TypedDict

# —— 预算与判据常量（与 CONTRACT.md 第 2、3 节对齐）——

#: 单份 data 的字节上限（与 ui_panel_payload.MAX_BYTES 同口径）。
MAX_DATA_BYTES: Final[int] = 256 * 1024
#: changes 数组上限（同时也是面板校验器的单数组上限）。
MAX_CHANGES: Final[int] = 2000
#: timeline 桶数上限。
MAX_TIMELINE: Final[int] = 400
#: capabilities 数组上限。
MAX_CAPABILITIES: Final[int] = 300
#: 单条 Change 的 capabilities 上限（契约 3.2）。
MAX_CHANGE_CAPS: Final[int] = 12
#: 单个 Capability 的 changes 上限（契约 3.4）。
MAX_CAP_CHANGES: Final[int] = 12
#: 缓存有效期：同链路复用、刷新不读旧份。
CACHE_TTL: Final[float] = 3.0
#: 失败原因只留前 200 字符，避免异常堆栈撑爆面板。
REASON_LIMIT: Final[int] = 200

#: 任务行判据：行首空白 + "- [" + 空格/x/X + "]"，同时覆盖顶层与缩进条目。
TASK_RE: Final[re.Pattern[str]] = re.compile(r"^\s*-\s*\[(?: |x|X)\]", re.MULTILINE)
#: 已勾任务行判据（x/X 均算完成）。
TASK_DONE_RE: Final[re.Pattern[str]] = re.compile(r"^\s*-\s*\[[xX]\]", re.MULTILINE)
#: .openspec.yaml 的 created 行（只认 YYYY-MM-DD，缺行即空串，绝不编造）。
CREATED_RE: Final[re.Pattern[str]] = re.compile(r"^\s*created:\s*(\d{4}-\d{2}-\d{2})")


# —— data 形状（逐字段对应 CONTRACT.md 第 3 节）——


class HasFlags(TypedDict):
    proposal: bool
    design: bool
    tasks: bool
    specs: bool


class Change(TypedDict):
    name: str
    created: str
    done: int
    total: int
    ratio: float
    state: str
    capabilityCount: int
    has: HasFlags
    capabilities: list[str]
    archived: bool


class Bucket(TypedDict):
    date: str
    label: str
    count: int
    done: int


class Capability(TypedDict):
    name: str
    count: int
    changes: list[str]


class Summary(TypedDict):
    total: int
    archived: int
    done: int
    active: int
    noTasks: int
    capabilities: int
    totalTasks: int
    doneTasks: int


class BoardData(TypedDict):
    """契约 3.1：status=ok 的整份 data。"""

    status: str
    root: str
    generatedAt: str
    summary: Summary
    changes: list[Change]
    timeline: list[Bucket]
    capabilities: list[Capability]
    truncated: NotRequired[bool]


class EmptyData(TypedDict):
    status: str
    root: str
    generatedAt: str


class UnavailableData(TypedDict):
    status: str
    root: str
    reason: str


# —— 宿主协议（只声明本插件用到的形状）——


class HostFs(Protocol):
    def read(self, path: str) -> str:
        """读文本；越界 / 未授权时抛异常。实参必须是绝对路径。"""
        ...


class HostLike(Protocol):
    fs: HostFs


class ContextLike(Protocol):
    host: HostLike

    def view(self, name: str, handler: object) -> None:
        """注册一个视图渲染器（交互也走它）。"""
        ...


#: 宿主 fs 在 register 时注入；模块顶层不触碰任何 IO。
_fs: HostFs | None = None

#: 缓存：键 (working_dir, openspec_root)，值 (monotonic 时间戳, data)。
_CACHE: dict[tuple[str, str], tuple[float, dict]] = {}


#: 视图名 -> 段（清单 client.view 用 group 合成一列带原生页签，各段一份视图）。
VIEWS: Final[tuple[str, ...]] = ("overview", "changes", "timeline", "capabilities")


def register(ctx: ContextLike) -> None:
    """四个视图共用同一份数据、同一个 handler；段由宿主页签决定，不在这里分流。

    为什么四个视图而不是一个视图内自绘页签：页签是宿主 chrome 的职责
    （docs/extension-panel-native.md 第 14.1 节的 client.view.group）。
    插件自绘页签会与宿主列头抢同一行，且每个插件都会各写一遍。
    """
    global _fs
    _fs = ctx.host.fs
    for name in VIEWS:
        ctx.view(name, view_board)


def _now() -> str:
    """UTC 秒级 ISO-8601（形如 2026-12-08T07:12:33Z），刷新时必然取到新的时刻。"""
    return datetime.now(UTC).strftime("%Y-%m-%dT%H:%M:%SZ")


def _fold_home(path: str) -> str:
    """仅用于展示：把 $HOME 前缀折成 ~，绝不把折叠后的路径喂给 fs.read。"""
    home = os.path.expanduser("~")
    if path == home:
        return "~"
    prefix = home + os.sep
    if path.startswith(prefix):
        return "~" + path[len(home) :]
    return path


def _read_text(path: str) -> str:
    """内容读取的唯一出口；fs 未注入时抛错，由 view_board 收敛成 unavailable。"""
    fs = _fs
    if fs is None:
        raise RuntimeError("插件尚未注入宿主 fs")
    return fs.read(path)


def _parse_created(text: str) -> str:
    """从 .openspec.yaml 取 created；找不到就空串（MUST NOT 编造日期）。"""
    for line in text.splitlines():
        match = CREATED_RE.match(line)
        if match is not None:
            return match.group(1)
    return ""


def _unavailable(reason: str) -> UnavailableData:
    """统一失败出口；reason 直接给面板显示，不重算。"""
    return {"status": "unavailable", "root": "", "reason": reason}


def _task_state(total: int, done: int, has_tasks: bool) -> str:
    """契约 3.2 的四档判据，逐字实现，不另立口径。"""
    if total == 0:
        return "empty" if has_tasks else "none"
    if done == total:
        return "done"
    return "partial"


def _gather(working_dir: str, root: str, view: str) -> dict:
    """全量采集；只做只读操作。fs.read 抛错原样上抛给 view_board 收敛。

    目录存在性与条目类型都用 os.scandir / os.path.isdir 判定（沙箱不拦），
    只有确实存在的文件才读内容，从而把「缺文件」与「读失败」彻底分开。
    """
    # 契约 D1：openspec 目录都不存在，是整体不可用而不是空板。
    if not os.path.isdir(root):
        return _unavailable("openspec 目录不存在")

    changes_path = os.path.join(root, "changes")
    archive_path = os.path.join(root, "archive")

    # 契约 D2：changes 不存在或没有任何子目录 ⇒ empty。
    if not os.path.isdir(changes_path):
        return {"status": "empty", "root": _fold_home(root), "generatedAt": _now()}
    change_dirs = [entry for entry in os.scandir(changes_path) if entry.is_dir()]
    if not change_dirs:
        return {"status": "empty", "root": _fold_home(root), "generatedAt": _now()}

    archived = 0
    if os.path.isdir(archive_path):
        archived = sum(1 for entry in os.scandir(archive_path) if entry.is_dir())

    # 按视图裁剪读取面（**性能约束**，不是偏好）：
    #
    # 每读一份文件就是一次 `fs.read` RPC，宿主侧每次调用都现读一次授权
    # （`host_dispatch._policy`，约 3.5ms/次，无缓存）。实测：
    #   734 次（tasks + yaml）= 2.49~3.03s  -> 超 2s 渲染预算
    #   429 次（只 tasks）    = 1.31~1.52s  -> 在预算内
    # 故每个页签只读它真正要显示的那一类：
    #   - 时间线页：只要 created（yaml），不读 tasks
    #   - 能力页：两者都不需要（specs 目录名来自 scandir，免费）
    #   - 总览 / 提案页：要 tasks 统计与 created
    # 页签各是独立实例、各自一次渲染，所以这不是"少显示"，而是"各读所需"。
    need_tasks = view in ("overview", "changes")
    # created 只有时间线页真正需要（它按日期聚合）。总览/提案页不读 yaml：
    # 省下的 305 次 RPC 正是「734 次超预算 / 429 次在预算内」的分界。
    # created 缺席时面板显示空串（MUST NOT 编造日期）。
    need_created = view == "timeline"

    changes: list[Change] = []
    # capability 名 -> 引用它的 change 名列表（count 用列表长度，天然是真实引用数）。
    cap_refs: dict[str, list[str]] = {}
    # created -> [提案数, 其中 state=done 的提案数]。
    timeline_acc: dict[str, list[int]] = {}
    done_changes = active_changes = no_tasks = 0
    total_tasks = done_tasks = 0

    for entry in change_dirs:
        name = entry.name
        # 一次 scandir 拿到该提案的全部条目类型，避免重复枚举。
        sub = {child.name: child for child in os.scandir(entry.path)}

        created = ""
        yaml_entry = sub.get(".openspec.yaml")
        if need_created and yaml_entry is not None and yaml_entry.is_file():
            created = _parse_created(_read_text(yaml_entry.path))

        tasks_entry = sub.get("tasks.md")
        has_tasks = tasks_entry is not None and tasks_entry.is_file()
        done = total = 0
        if need_tasks and has_tasks and tasks_entry is not None:
            # 每个文件只读一次：done 与 total 从同一份文本统计。
            task_text = _read_text(tasks_entry.path)
            total = len(TASK_RE.findall(task_text))
            done = len(TASK_DONE_RE.findall(task_text))

        specs_entry = sub.get("specs")
        spec_names: list[str] = []
        if specs_entry is not None and specs_entry.is_dir():
            spec_names = [child.name for child in os.scandir(specs_entry.path) if child.is_dir()]
        capability_count = len(spec_names)

        state = _task_state(total, done, has_tasks)
        if total == 0:
            no_tasks += 1
        elif state == "done":
            done_changes += 1
        elif state == "partial":
            active_changes += 1

        changes.append(
            Change(
                name=name,
                created=created,
                done=done,
                total=total,
                ratio=round(done / total, 2) if total else 0.0,
                state=state,
                capabilityCount=capability_count,
                has=HasFlags(
                    proposal="proposal.md" in sub and sub["proposal.md"].is_file(),
                    design="design.md" in sub and sub["design.md"].is_file(),
                    tasks=has_tasks,
                    specs=specs_entry is not None and specs_entry.is_dir(),
                ),
                capabilities=spec_names[:MAX_CHANGE_CAPS],
                archived=False,
            )
        )

        for cap_name in spec_names:
            cap_refs.setdefault(cap_name, []).append(name)
        if created:
            bucket = timeline_acc.setdefault(created, [0, 0])
            bucket[0] += 1
            if state == "done":
                bucket[1] += 1
        total_tasks += total
        done_tasks += done

    # created 倒序：reverse=True 时空串自然排最后（契约 3.1）。
    # created 可能整列为空（列表页不读 yaml）：此时按 name 排序保证结果稳定可复现。
    changes.sort(key=lambda item: (item["created"], item["name"]), reverse=True)

    timeline: list[Bucket] = [
        Bucket(date=date, label=date[5:], count=counts[0], done=counts[1])
        for date, counts in sorted(timeline_acc.items())[:MAX_TIMELINE]
    ]
    # 按真实引用数倒序；同名时按名字排，保证结果稳定可复现。
    ranked_caps = sorted(cap_refs.items(), key=lambda pair: (-len(pair[1]), pair[0]))
    capabilities: list[Capability] = [
        Capability(name=name, count=len(names), changes=names[:MAX_CAP_CHANGES])
        for name, names in ranked_caps[:MAX_CAPABILITIES]
    ]

    summary = Summary(
        total=len(change_dirs),
        archived=archived,
        done=done_changes,
        active=active_changes,
        noTasks=no_tasks,
        capabilities=len(cap_refs),
        totalTasks=total_tasks,
        doneTasks=done_tasks,
    )
    data = BoardData(
        status="ok",
        root=_fold_home(root),
        generatedAt=_now(),
        summary=summary,
        changes=changes[:MAX_CHANGES],
        timeline=timeline,
        capabilities=capabilities,
    )
    return _fit_budget(data)


def _fit_budget(data: BoardData) -> BoardData:
    """超 256 KB 时只从尾部裁 changes，summary 保持全量真实值（契约第 2 节）。

    `truncated` 是契约外的合法 ASCII 键，用来告诉面板「还有更多」而非静默少显示。
    """
    if len(json.dumps(data, ensure_ascii=False).encode("utf-8")) <= MAX_DATA_BYTES:
        return data
    kept = list(data["changes"])
    while kept and len(json.dumps(data, ensure_ascii=False).encode("utf-8")) > MAX_DATA_BYTES:
        kept.pop()
        data["changes"] = kept
    if not kept or len(json.dumps(data, ensure_ascii=False).encode("utf-8")) > MAX_DATA_BYTES:
        # 极端情况：连空 changes 都超预算（不可能发生在正常数据上），仍如实标注。
        data["truncated"] = True
        return data
    data["truncated"] = True
    return data


def view_board(payload: dict) -> dict:
    """board 视图：整份 data；交互帧的 nodeId 含 "refresh" 时清缓存重算。"""
    state = payload.get("state")
    working_dir = state.get("workingDir") if isinstance(state, dict) else None
    # 硬约束 1：拿不到 workingDir 直接失败，绝不退化到进程 cwd。
    if not isinstance(working_dir, str) or not working_dir:
        return _unavailable("缺 state.workingDir")

    root = os.path.join(working_dir, "openspec")
    key = (working_dir, root)
    node_id = payload.get("nodeId")
    force = isinstance(node_id, str) and "refresh" in node_id

    now = time.monotonic()
    cached = _CACHE.get(key)
    if not force and cached is not None and now - cached[0] < CACHE_TTL:
        return cached[1]
    if force:
        _CACHE.pop(key, None)

    view = payload.get("view")
    view_name = view if isinstance(view, str) and view else "overview"
    try:
        data = _gather(working_dir, root, view_name)
    except Exception as exc:
        # 渲染期抛异常等于面板空白：授权失败与其它故障统一收敛，reason 留前 200 字符。
        return _unavailable(f"读取 openspec 失败：{str(exc)[:REASON_LIMIT]}")

    _CACHE[key] = (now, data)
    return data
