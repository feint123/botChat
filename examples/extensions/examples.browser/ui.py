"""浏览器样例插件 —— 面板内嵌 `WKWebView`；服务端只管「已保存网页」这份清单。

`Panels/Browser.swift` 管三条边界：可出网且执行远程 JS、MUST NOT 读本地文件、**元素选择与标签页
都在客户端本地、服务端不参与**（地址栏、前进后退、`target=_blank` 就地打开全是面板的事）。本文件
因此**不做任何网页抓取**（也没请求 `net` 权限），只维护一份书签清单：落盘
`~/.botchat/browser/bookmarks.json`（经 `ctx.host.fs.read` / `write`；清单 `permissions` 请求同一
前缀，两侧都过 `expanduser` 故同形对齐）。四个动作按 `payload["nodeId"]` 分流、实参从
`arguments` / `values` 读：`commit` 记一次页面加载（`visited` +1，**不落盘**，它是往返探针）；
`save` 保存当前页（同 url 覆盖标题与时间）；`remove` 按 `id` 删一条；`clear` 清空全部 —— 后三个
都落盘。上限 200 条 / 标题 200 字符 / url 2000 字符，另有按字节的兜底。

降级：未授权 / 宿主不可达时读异常当「没有数据」、写异常变一句中文提示；改动仍在本进程内存里生效，
`notice` 明确「重启即丢」，MUST NOT 静默成功。读盘只在首次渲染、写盘只在动作 handler 里。
"""

from __future__ import annotations

import json
from collections.abc import Callable
from datetime import UTC, datetime
from typing import Final, Protocol, TypedDict, cast
from urllib.parse import urlsplit
from uuid import uuid4

#: 书签文件（清单 `permissions.fs.read` / `fs.write` 必须与此同前缀）。
DATA_PATH: Final[str] = "~/.botchat/browser/bookmarks.json"
#: 缺省主页：静态、无登录、无追踪，便于确认「渲染通了」而不是「被拦了」。
DEFAULT_HOME: Final[str] = "https://example.com/"
#: 面板标题与 scheme 边界：插件资产，随 data 下发，不写进面板源码。
PANEL_TITLE: Final[str] = "浏览器"
BOUNDARY: Final[str] = "只允许 http / https；本地文件与其它协议会被面板拒绝"
#: 服务端独立再审一次的 scheme 白名单：面板已被拦过不构成绕过服务端的理由。
ALLOWED_SCHEMES: Final[tuple[str, ...]] = ("http", "https")
#: 条数 / 标题 / url 三条上限。超 url 上限整条拒存 —— 截断 url 只会得到打不开的地址。
MAX_BOOKMARKS: Final[int] = 200
TITLE_LIMIT: Final[int] = 200
URL_LIMIT: Final[int] = 2000
#: 序列化字节上限（契约是 panel data ≤256 KB）；schema 版本供读侧判兼容。
MAX_BYTES: Final[int] = 200 * 1024
SCHEMA_VERSION: Final[int] = 1
#: 授权说明（本插件的权限事实，故归服务端）：请求了哪两个前缀、未授权时会怎样。
PERMISSION_HINT: Final[str] = (
    "本插件请求 fs.read 与 fs.write 授权到 ~/.botchat/browser；"
    "未授权时改动只在进程内存里，重启即丢。"
)
#: 降级文案：写盘不可用时 MUST 说清楚，MUST NOT 让用户以为已保存。
DEGRADED_NOTICE: Final[str] = "未授权 fs，改动只在本次进程内，重启即丢"

#: 宿主上行 chrome 声明动作时的节点 id 前缀（`_chrome.action.<id>`）。
CHROME_ACTION_PREFIX: Final[str] = "_chrome.action."

class Bookmark(TypedDict):
    """一条已保存网页；四个键是面板的读数名，MUST NOT 改名。"""

    id: str
    url: str
    title: str
    savedAt: str


class HostFs(Protocol):
    """`ctx.host.fs` 的形状（写权限不隐含读权限，故两个方法各自抛）。"""

    def read(self, path: str) -> str: ...
    def write(self, path: str, text: str) -> None: ...


class HostLike(Protocol):
    """`ctx.host`：宿主把 `fs` 挂在它下面（`net` / `llm` 本插件不碰，故不声明）。"""

    fs: HostFs


class ContextLike(Protocol):
    """`register(ctx)` 收到的上下文：本插件只用 `host.fs`。"""

    host: HostLike

    def view(self, name: str, handler: Callable[[dict[str, object]], dict[str, object]]) -> None:
        """注册一个视图渲染器（交互也走它）。"""


class _HostStorage:
    """走 `ctx.host.fs` 的存储实现；异常一律转成「没有数据 / 保存失败」。"""

    def __init__(self, fs: HostFs) -> None:
        self._fs: HostFs = fs

    def read(self) -> str | None:
        # 未授权 / 文件不存在 / 宿主不可达对插件是同一件事：当「没有数据」，不改内存态。
        try:
            return self._fs.read(DATA_PATH)
        except Exception:
            return None

    def write(self, text: str) -> str | None:
        # 写失败 MUST NOT 静默，否则用户会以为已保存。
        try:
            self._fs.write(DATA_PATH, text)
        except Exception as exc:
            return f"保存失败：{exc}"
        return None


_storage: _HostStorage | None = None
_bookmarks: list[Bookmark] = []
_loaded: bool = False
#: 读盘发现文件结构不对的原因（只影响提示文案，不改数据）；下面是活体探针（不持久化）。
_load_warning: str | None = None
_visits: dict[str, int] = {}
_last: dict[str, tuple[str, str]] = {}


def use_storage(storage: _HostStorage | None) -> None:
    """替换数据源并丢弃进程内缓存（`register` 与测试共用这一入口）。"""
    global _storage, _loaded, _load_warning
    _storage = storage
    _loaded = False
    _load_warning = None


def _is_web_url(url: str) -> bool:
    """是否 http / https 且带主机名（`https://` 这种空壳不算合法地址）。"""
    try:
        parts = urlsplit(url)
    except ValueError:
        return False
    return parts.scheme.lower() in ALLOWED_SCHEMES and parts.netloc != ""


def _decode_bookmark(entry: object) -> Bookmark | None:
    """解码单条：任何一个必需字段不合格就整条丢弃（不猜、不补默认值）。"""
    raw: dict[str, object] = dict(cast(dict[str, object], entry)) if isinstance(entry, dict) else {}
    bookmark_id, url, title = raw.get("id"), raw.get("url"), raw.get("title")
    if not isinstance(bookmark_id, str) or bookmark_id == "" or not isinstance(title, str):
        return None
    if not isinstance(url, str) or not _is_web_url(url):
        return None
    return {"id": bookmark_id, "url": url, "title": title, "savedAt": _as_text(raw.get("savedAt"))}


def parse_bookmarks(text: str) -> tuple[list[Bookmark], str | None]:
    """解析文件文本；结构不对时返回空列表 + 原因（MUST NOT 抛给渲染层）。"""
    try:
        raw = cast(object, json.loads(text))
    except json.JSONDecodeError:
        return [], "数据文件不是合法 JSON，已按空清单显示（下次保存会覆盖它）"
    items = cast(dict[str, object], raw).get("bookmarks") if isinstance(raw, dict) else None
    if not isinstance(items, list):
        return [], "数据文件结构不对（缺 bookmarks 数组），已按空清单显示"
    decoded = [item for item in map(_decode_bookmark, cast(list[object], items)) if item]
    return decoded, None


def _trim() -> None:
    """守住条数 ≤`MAX_BOOKMARKS`、序列化 ≤`MAX_BYTES`：超限丢列表尾（最旧那条）；体积按
    `encode()` 后的字节数算（中文一字符多字节，取字符数会低估）。"""
    del _bookmarks[MAX_BOOKMARKS:]
    while _bookmarks and len(json.dumps(_bookmarks, ensure_ascii=False).encode()) > MAX_BYTES:
        _bookmarks.pop()


def _ensure_loaded() -> None:
    """首次需要数据时读盘（渲染期读盘合法、写盘会被宿主拒）。"""
    global _bookmarks, _loaded, _load_warning
    if _loaded:
        return
    _loaded = True
    text = None if _storage is None else _storage.read()
    if text is not None:
        _bookmarks, _load_warning = parse_bookmarks(text)
        _trim()


def _persist() -> str | None:
    """把内存态整份写回；返回要展示的提示或 None（写成功、无需提示）。"""
    global _load_warning
    if _storage is None:
        return DEGRADED_NOTICE
    body: list[dict[str, object]] = [dict(item) for item in _bookmarks]
    error = _storage.write(json.dumps({"schemaVersion": SCHEMA_VERSION, "bookmarks": body}))
    if error is not None:
        return f"{error}（{DEGRADED_NOTICE}）"
    _load_warning = None
    return None


def save_bookmark(url: str, title: str) -> str | None:
    """保存一条；同 url 覆盖标题与 savedAt、不新增重复行。返回提示或 None。"""
    cleaned = url.strip()
    if not _is_web_url(cleaned):
        return f"只接受 http / https 地址，已拒绝保存：{cleaned or '（空）'}"
    if len(cleaned) > URL_LIMIT:
        return f"网址超过 {URL_LIMIT} 字符，没有保存"
    title = title.strip() or cleaned
    # 复用旧 id（面板行身份不跳），先摘旧行再插最前：「更新并置顶」一句话表达、不会重复。
    old_id = next((item["id"] for item in _bookmarks if item["url"] == cleaned), "")
    _bookmarks[:] = [item for item in _bookmarks if item["url"] != cleaned]
    stamp = datetime.now(UTC).strftime("%Y-%m-%dT%H:%M:%SZ")
    entry = Bookmark(
        id=old_id or uuid4().hex[:12], url=cleaned, title=title[:TITLE_LIMIT], savedAt=stamp
    )
    _bookmarks.insert(0, entry)
    _trim()
    return _persist()


def remove_bookmark(bookmark_id: str) -> str | None:
    """按 id 删一条；未命中返回「已不存在」（不写盘、不改数据）。"""
    if bookmark_id == "":
        return "缺少要删除的 id"
    kept = [item for item in _bookmarks if item["id"] != bookmark_id]
    if len(kept) == len(_bookmarks):
        return "这条已不存在"
    _bookmarks[:] = kept
    return _persist()


def clear_bookmarks() -> str | None:
    """清空全部并落盘；本来就是空的则什么都不做。"""
    if not _bookmarks:
        return "没有已保存的网页"
    _bookmarks.clear()
    return _persist()


def _as_text(value: object) -> str:
    """取字符串字段；非字符串当空串（入参一律 `object`，逐个收窄，不用 Any）。"""
    return value if isinstance(value, str) else ""


def _argument(payload: dict[str, object], name: str) -> str:
    """取字符串实参：`arguments`（面板 dispatch 通道）与 `values`（表单通道）都认。"""
    for key in ("arguments", "values"):
        source = payload.get(key)
        if not isinstance(source, dict):
            continue
        value = cast(dict[str, object], source).get(name)
        if isinstance(value, str):
            return value
    return ""


def _handle_node(payload: dict[str, object]) -> str | None:
    """执行一次节点动作并返回提示或 None：`commit` 是探针（不落盘），其余三个各自落盘。"""
    node_id = _as_text(payload.get("nodeId"))
    if node_id.startswith(CHROME_ACTION_PREFIX):
        # 清单声明的 header 动作被宿主上行时带前缀；前缀不是另一种语义，剥掉即可。
        node_id = node_id[len(CHROME_ACTION_PREFIX) :]
    if node_id == "commit":
        key = _as_text(payload.get("instanceKey"))
        url = _argument(payload, "url")
        if url:
            _visits[key] = _visits.get(key, 0) + 1
            _last[key] = (url, _argument(payload, "title"))
        return None
    if node_id == "save":
        return save_bookmark(_argument(payload, "url"), _argument(payload, "title"))
    if node_id == "remove":
        return remove_bookmark(_argument(payload, "id"))
    return clear_bookmarks() if node_id == "clear" else None


def panel_data(instance_key: str, *, notice: str = "") -> dict[str, object]:
    """面板数据（`botchat.panel/1`）：只给事实，文案归面板。"""
    last_url, last_title = _last.get(instance_key, ("", ""))
    rows: list[dict[str, object]] = [dict(item) for item in _bookmarks]
    return {
        "title": PANEL_TITLE,
        "home": DEFAULT_HOME,
        "visited": _visits.get(instance_key, 0),
        "lastUrl": last_url,
        "lastTitle": last_title,
        "boundary": BOUNDARY,
        "permissionHint": PERMISSION_HINT,
        "notice": notice,
        "bookmarks": rows,
    }


def render_main(payload: dict[str, object]) -> dict[str, object]:
    """`panel` 挂载点的视图数据：先执行动作，再回整份新数据。

    动作失败 MUST NOT 冒泡（否则整帧被拒、用户看到空白面板）：各处转文案，此处再兜一道。
    """
    try:
        _ensure_loaded()
        notice = _handle_node(payload) or _load_warning or ""
    except Exception as exc:
        notice = f"面板动作失败：{exc}"
    return panel_data(_as_text(payload.get("instanceKey")), notice=notice)


def register(ctx: ContextLike) -> None:
    """插件唯一入口（`server.ui.entry` 指向本文件）。"""
    use_storage(_HostStorage(ctx.host.fs))
    ctx.view("main", render_main)
