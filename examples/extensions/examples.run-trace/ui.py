"""`examples.run-trace` 的展示层：宿主轨迹读口 → `botchat.panel/1` data 的唯一投影点。

**纯函数**：零 IO、零写、渲染期无副作用（同一份输入必得同一份 data）—— 于是「打开一次」与
「点一次刷新」在服务端是同一段代码（`design.md` D7：重渲染即刷新，不建定时器、不做轮内推送）。
点某条工具看详情也走同一段代码：载荷的 `nodeId="drill"` + `arguments.callId` 化成一次
`trace.tool(call_id=...)`，结果作为 `drill` 段**附加**在列表上（列表照常给，面板刷新后不丢
上下文）；`drill` 键只在确实发起了下钻时出现 —— 与 `runs` 同一条纪律：缺席不是空对象。
"""

from __future__ import annotations

import json
from collections.abc import Mapping
from typing import Final, Protocol, cast

#: 视图 id / 标题：与清单三处声明同值，便于两侧对照。
VIEW_ID: Final[str] = "run-trace"
TITLE: Final[str] = "运行轨迹"
MAX_TURNS: Final[int] = 20  # 一页多少轮（spec「默认页大小 MUST 为 20 轮」），MUST NOT 抬高
MAX_TOOLS_PER_LIST: Final[int] = 40  # 单层显示上限：可读性与载荷预算的双重上限
MAX_SUBAGENTS_PER_TURN: Final[int] = 20
BUDGET_BYTES: Final[int] = 192 * 1024  # 硬顶 256 KB，留出信封与固定键余量
#: 下钻的交互节点 id：面板点工具行时原样回传（两侧共享的字面量，改一侧就得改另一侧）。
DRILL_NODE: Final[str] = "drill"
#: 取不到数据时的说明文案（键是内部原因码；面板对未知取值原样回显，故这里是中文句子）。
REASON_TEXTS: Final[dict[str, str]] = {
    "no_trace_api": "宿主版本不支持轨迹读口（缺少 ext.host.trace），拿不到运行轨迹",
    "no_tool_api": "宿主版本不支持单条工具读口（缺 ext.host.trace.tool），看不到这次的入参与返回",
    "tool_not_found": "宿主找不到这次工具调用（它可能已不在当前会话的轨迹里）",
    "permission_denied": "本插件没有会话读权限（清单需声明 permissions.conversation: [read]）",
    "method_missing": "宿主不认轨迹读口方法（宿主版本过旧），拿不到运行轨迹",
    "host_unavailable": "宿主当前不可用，取不到运行轨迹",
    "malformed": "宿主返回的轨迹形状不可读（缺 turns 列表）",
    "read_failed": "读取运行轨迹失败，稍后点刷新重试",
}
#: 跨界错误码 → 原因码。**只读 `code`**：跨进程后异常类身份不传递（`host_faults` 的硬约束）。
CODE_REASONS: Final[dict[int, str]] = {
    -32001: "permission_denied",
    -32004: "permission_denied",  # PERMISSION_DENIED / SANDBOX
    -32601: "method_missing",
    -32002: "host_unavailable",  # METHOD_NOT_FOUND / UNAVAILABLE
    -32008: "host_unavailable",
    -32011: "tool_not_found",  # TRANSPORT / NOT_FOUND
}


class TraceApi(Protocol):
    """`ctx.host.trace` 的形状；`tool` 在旧宿主上可能整个缺席，故调用侧先探测再调。"""

    def turns(self, limit: int = MAX_TURNS) -> object: ...
    def tool(self, call_id: str) -> object: ...


class ViewContext(Protocol):
    """`register(ctx)` 需要的注册面：`host` 取读口，`view` 注册渲染器。"""

    host: object

    def view(self, name: str, handler: object) -> None: ...


def register(ctx: ViewContext) -> None:
    """插件唯一入口：注册面板视图；读口在注册期取一次并捕获（渲染期不探测宿主属性）。"""
    api = trace_api(ctx.host)

    def render_view(payload: object) -> dict[str, object]:  # 渲染与交互共用这一个入口
        raw, reason = fetch(api)
        call_id = drill_call_id(payload)
        if call_id is None:  # 没点工具 ⇒ 与未接交互时逐字节一致
            return panel_data(raw, reason=reason)
        # 先读下钻再算列表：drill 的字节当预留额度，于是超预算时被砍的只会是轮。
        drill = drill_data(api, call_id)
        data = panel_data(raw, reason=reason, reserve=_json_size({"drill": drill}))
        data["drill"] = drill
        return _clip_drill(data, drill)

    ctx.view(VIEW_ID, render_view)


def trace_api(host: object) -> TraceApi | None:
    """从宿主取 `trace` 命名空间；不支持时 `None`（不猜、不抛：`getattr` 而非 `isinstance`）。"""
    namespace = cast("object", getattr(host, "trace", None))
    if namespace is None or not callable(cast("object", getattr(namespace, "turns", None))):
        return None
    return cast("TraceApi", namespace)


def fetch(api: TraceApi | None) -> tuple[dict[str, object] | None, str]:
    """调用读口；返回 `(原始载荷, 取不到的原因码)`。成功时原因码是空串。"""
    if api is None:
        return None, "no_trace_api"
    try:
        result = api.turns(limit=MAX_TURNS)
    except Exception as exc:  # 读口失败 MUST NOT 让面板整张崩：降级成可读占位
        return None, reason_of(exc)
    if not isinstance(result, dict):  # 形状不可读：MUST NOT 猜字段，直接降级
        return None, "malformed"
    return cast("dict[str, object]", result), ""


def reason_of(exc: BaseException) -> str:
    """异常 → 原因码：先读 `code`，再读 `details["code"]`，都没有即 `read_failed`。"""
    details = getattr(exc, "details", None)
    blob = cast("dict[object, object]", details) if isinstance(details, dict) else {}
    codes = (getattr(exc, "code", None), blob.get("code"))
    found = [c for c in codes if isinstance(c, int) and not isinstance(c, bool)]
    return CODE_REASONS.get(found[0], "read_failed") if found else "read_failed"


def drill_call_id(payload: object) -> str | None:
    """交互载荷 → 要下钻的 `callId`；认不出 / 不完整一律 `None`（当作这次没点，列表照常给）。

    载荷可能是渲染载荷、别的按钮的交互、或宿主另一副形状：这些 MUST NOT 变成面板报错，也 MUST NOT 让
    列表消失 —— `drill` 缺席只当「没点」。
    """
    fields = cast("dict[str, object]", payload) if isinstance(payload, dict) else {}
    arguments = fields.get("arguments")
    if _text(fields, "nodeId") != DRILL_NODE or not isinstance(arguments, dict):
        return None
    return _text(cast("dict[str, object]", arguments), "callId") or None


def drill_data(api: TraceApi | None, call_id: str) -> dict[str, object]:
    """一条工具的完整入参与返回；取不到一律降级成 `available: false` + 中文原因。"""
    # 先探测 `.tool` 再调：旧宿主的 `trace` 只有 `turns`，那时得说清「宿主不支持下钻」而不是
    # 「读取失败」—— 前者只能升级宿主，后者点刷新或许就好，面板上是两条不同的提示。
    if api is None or not callable(cast("object", getattr(api, "tool", None))):
        return _drill_row(None, call_id, "no_trace_api" if api is None else "no_tool_api")
    try:
        return _drill_row(api.tool(call_id=call_id), call_id, "malformed")
    except Exception as exc:  # 权限拒绝 / 方法不存在 / 作用域无绑定 / 读失败都走这条降级
        return _drill_row(None, call_id, reason_of(exc))


def _drill_row(raw: object, call_id: str, reason: str = "") -> dict[str, object]:
    """`drill` 段的唯一构造点：`available` 与内容一起决定，MUST NOT 出现「有内容却不可用」。"""
    if not isinstance(raw, dict):
        text = REASON_TEXTS.get(reason, REASON_TEXTS["read_failed"])
        return {"available": False, "reason": text, "callId": call_id}
    item = cast("dict[str, object]", raw)
    # 宿主没回 `callId` 就用请求里的（寻址事实以请求为准）
    row: dict[str, object] = {"available": True, "reason": ""}
    row["callId"] = _text(item, "callId") or call_id
    row |= {key: _text(item, key) for key in ("name", "status", "args", "result")}
    row |= {key: _int(item.get(key)) for key in ("argsChars", "resultChars")}
    row |= {key: item.get(key) is True for key in ("argsTruncated", "resultTruncated")}
    row["hasResult"] = item.get("hasResult") is True
    _copy(row, item, ("startedAt", "endedAt", "durationMs"))
    return row


def _clip_drill(data: dict[str, object], drill: dict[str, object]) -> dict[str, object]:
    """drill 单独装不下时再截原文：`*Chars` 保持原值、`*Truncated` 置 `true`（不静默半段）。"""
    for key in ("result", "args"):
        while _text(drill, key) and (excess := _json_size(data) - BUDGET_BYTES) > 0:
            raw = _text(drill, key).encode("utf-8")
            # 多让 32 字节：截断标记自己也要进载荷，否则砍完仍超。
            drill[key] = raw[: max(0, len(raw) - excess - 32)].decode("utf-8", "ignore")
            drill[f"{key}Truncated"] = True
    return data


def panel_data(
    raw: Mapping[str, object] | None, *, reason: str = "", reserve: int = 0
) -> dict[str, object]:
    """一份合法 data：任何情况都返回共享键集；`runs` 只在取到数据时出现（缺席 ≠ 空数组）。

    `reserve` 是「已决定附加的段的字节数」（今天只有 `drill`），先于列表从额度里扣掉：于是超预算时
    被砍的只会是轮，详情区永远有位置。
    """
    # 取不到数据时 MUST NOT 声称「一轮都没跑过」——那是把「没数据」当成「没跑过」。
    text = "" if raw is not None else REASON_TEXTS.get(reason, REASON_TEXTS["read_failed"])
    head: dict[str, object] = {"available": raw is not None, "reason": text, "title": TITLE}
    head |= {"limit": MAX_TURNS, "turnCount": 0, "hiddenRuns": 0, "hasMore": False}
    head |= {"truncatedTools": 0, "hiddenSubagents": 0, "summary": "", "notice": text}
    if raw is None:
        head["summary"] = "取不到运行轨迹"
        return head
    turns = [turn for item in _items(raw.get("turns")) if (turn := decode_turn(item)) is not None]
    turns.sort(key=_sort_key)
    kept, dropped = fit(turns, overhead=_json_size(head) + reserve)
    # 宿主侧的字节裁剪（`truncatedTurns`）与本地裁剪合并计数：两者都是「这一页不完整」。
    hidden = dropped + _int(raw.get("truncatedTurns"))
    head["truncatedTools"] = sum(_int(turn.get("truncatedTools")) for turn in kept)
    head["hiddenSubagents"] = sum(_int(turn.get("hiddenSubagents")) for turn in kept)
    head["hasMore"] = raw.get("hasMore") is True or hidden > 0
    summary, notice = headline(kept, hidden, bool(head["hasMore"]), head)
    head |= {"turnCount": len(kept), "hiddenRuns": hidden, "runs": kept}
    head |= {"summary": summary, "notice": notice}
    return head


def decode_turn(item: Mapping[str, object]) -> dict[str, object] | None:
    """解一条轮；`turnId` 缺失即整条丢弃（不猜、不补）。"""
    turn_id = _text(item, "turnId")
    if turn_id == "":
        return None
    turn: dict[str, object] = {"turnId": turn_id, "label": _text(item, "label")}
    turn["status"] = _text(item, "status")
    _copy(turn, item, ("index", "startedAt", "endedAt", "durationMs"))
    turn["tools"], hidden_tools = _decode_layer(item.get("tools"), MAX_TOOLS_PER_LIST, agent=False)
    turn["subagents"], hidden_subagents = _decode_layer(
        item.get("subagents"), MAX_SUBAGENTS_PER_TURN, agent=True
    )
    turn["truncatedTools"] = _int(item.get("truncatedTools")) + hidden_tools
    turn["hiddenSubagents"] = hidden_subagents
    return turn


def _decode_layer(value: object, limit: int, *, agent: bool) -> tuple[list[dict[str, object]], int]:
    """解一层行（工具层 / 子代理层）：按 `limit` 裁，返回 `(保留项, 被裁条数)`。

    两层同构：子代理的缺席判据是「既无身份也无名字」，且多挂一层工具与自己的裁剪计数；工具层则多
    透出 `callId`（下钻的唯一寻址键）与 `label`。身份读 `runId` 并容忍 `taskId`。
    """
    rows: list[dict[str, object]] = []
    for item in _items(value):
        name = _text(item, "name")
        who = _text(item, "runId") or _text(item, "taskId")
        if not name and (not who or not agent):
            continue
        row: dict[str, object] = {"taskId": who, "name": name} if agent else {"name": name}
        row["status"] = _text(item, "status")  # 恒在：空串也是事实，面板只判空
        if not agent:
            row["label"] = _text(item, "label")
        _copy(row, item, ("startedAt", "endedAt", "durationMs"))
        if agent:
            row["tools"], hidden = _decode_layer(item.get("tools"), MAX_TOOLS_PER_LIST, agent=False)
            row["truncatedTools"] = _int(item.get("truncatedTools")) + hidden
        elif (call_id := _text(item, "id")) != "":
            row["callId"] = call_id
        rows.append(row)
    rows.sort(key=_sort_key)
    return rows[:limit], max(0, len(rows) - limit)


def fit(turns: list[dict[str, object]], *, overhead: int) -> tuple[list[dict[str, object]], int]:
    """按字节预算贪心装轮（顺序不变）：返回 `(保留项, 未显示轮数)`。"""
    kept: list[dict[str, object]] = []
    for turn in turns:
        size = _json_size(turn) + 1
        if kept and overhead + size > BUDGET_BYTES:
            break
        kept.append(turn)
        overhead += size
    return kept, len(turns) - len(kept)


def headline(
    turns: list[dict[str, object]], hidden: int, has_more: bool, head: Mapping[str, object]
) -> tuple[str, str]:
    """头部两句话：`(一句话摘要, 提示)`，提示为空串表示无需提示。"""
    # 「装不下的轮」与「更早的轮次」两条尾巴；工具数只数已下发的（与面板侧逐项一致）。
    tail = [f"还有 {hidden} 轮未显示（超出载荷预算）"] if hidden > 0 else []
    tail += ["更早的轮次不在本页"] if has_more else []
    tools = sum(len(_items(turn.get("tools"))) for turn in turns)
    subs = [sub for turn in turns for sub in _items(turn.get("subagents"))]
    count = tools + sum(len(_items(sub.get("tools"))) for sub in subs)
    truncated, subagents = _int(head.get("truncatedTools")), _int(head.get("hiddenSubagents"))
    notice = [f"还有 {truncated} 项工具未显示（超出单轮显示上限）"] if truncated > 0 else []
    notice += [f"还有 {subagents} 个子代理未显示"] if subagents > 0 else []
    return " · ".join([f"{len(turns)} 轮", f"{count} 次工具", *tail]), "；".join([*notice, *tail])


def _sort_key(item: Mapping[str, object]) -> tuple[str, str]:
    """同层排序键：起始时刻（ISO-8601 字典序即时序）+ 身份。缺席者排最前，MUST NOT 冒充「最晚」。"""
    identity = _text(item, "turnId") or _text(item, "taskId") or _text(item, "name")
    return (_text(item, "startedAt"), identity)


def _copy(target: dict[str, object], source: Mapping[str, object], keys: tuple[str, ...]) -> None:
    """照搬若干可选键（字符串与时刻 / `durationMs`）：只搬"算得出来"的那些。"""
    # 空串 / 布尔 / 负数 / 缺席一律不出现 —— 缺席就是事实（进行中、未配对、算不出来）。
    for key in keys:
        value = source.get(key)
        counted = _int(value) and not isinstance(value, bool)
        if counted or (isinstance(value, str) and value):
            target[key] = value


def _text(source: Mapping[str, object], key: str) -> str:
    """取字符串字段；缺 / 非字符串即空串（面板只需判空，不用管 JSON 类型）。"""
    value = source.get(key)
    return value if isinstance(value, str) else ""


def _int(value: object) -> int:
    """取非负整数；其余一律 `0`（只用于**派生合计**，不用于透传事实）。"""
    return value if isinstance(value, int) and not isinstance(value, bool) and value >= 0 else 0


def _items(value: object) -> list[Mapping[str, object]]:
    """数组取值：非数组给空列表，数组里的非对象项逐项丢弃（不猜、不崩）。"""
    items: list[object] = cast("list[object]", value) if isinstance(value, list) else []
    return [cast("dict[str, object]", item) for item in items if isinstance(item, dict)]


def _json_size(value: object) -> int:
    """一份 JSON 值的序列化字节数（载荷预算的唯一度量口径）。"""
    return len(json.dumps(value, ensure_ascii=False).encode("utf-8"))
