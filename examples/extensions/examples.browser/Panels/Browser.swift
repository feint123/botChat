//  Browser.swift — `examples.browser` 的 `panel` 视图面板
//
//  **这个文件不编进 app**：它随插件包分发，由宿主编译（源码形态）或直接加载（预编形态）成 bundle。
//  契约见 `docs/extension-panel-native.md`：§四「内嵌网页」的边界 + §十四 chrome 声明面。
//
//  ## 形态限制：本文件为什么超过 300 行（AGENTS §2.3 的「尽量」在这里不可兼顾）
//
//  `scripts/build-panel.py --source` 只收**一个** `.swift` 文件：它把「面板源 + SDK 源」两份交给
//  swiftc，包内其它 `.swift` 一个都不编。所以多标签页模型、元素拾取脚本、注入脚本与全部视图
//  MUST 待在本文件里 —— 拆出去只会得到「不在编译输入里的死文件」，那比超行数更坏。
//  真实行数 1154（超 AGENTS §2.3 的「尽量 ≤300」）。成因按 `MARK: -` 分段实测：
//  注入脚本那段 JS 字符串 220 行、视图 252 行，其余 657 行是标签页模型 / 已存网页 / 拾取命令 /
//  两个 delegate 实现 / webview 容器与容器桥。三段功能各占一块，没有一段是为「看起来完整」写的；
//  而这三段的任何一段都离不开本文件（见上一条：拆出去就不在编译输入里）。
//
//  ## 与其它样例最大的不同：`update(data:)` MUST NOT 重建 `WKWebView`
//
//  `HelloMain.swift` 之类样例在每次 `update(data:)` 里换掉 `hosting.rootView` —— 对无状态视图
//  没问题，对浏览器是致命的：换一次根视图就换一个 `WKWebView`，页面会被反复重载、滚动位置与
//  登录态全丢。所以这里反过来做：
//
//  - 每个标签页（`BrowserTab`）**自己持有** `WKWebView`；模型（`BrowserModel`）持有标签页数组；
//  - `update(data:)` 只改模型字段，根视图**始终是同一个** `NSHostingView`；
//  - 切标签页只换「挂上去的那个实例」（`WebViewContainer` 带 `.id(tab.id)`），webview 本体一动不动
//    ⇒ 滚动位置与登录态都在。
//
//  ## 三条边界（用户裁定，见 §四「内嵌网页」）
//
//  1. **可出网、可执行远程 JS**：`allowsContentJavaScript` 保持开启。JS 只在用户点「选取元素」时
//     注入一次、退出即拆（MUST NOT 常驻注入）。
//  2. **MUST NOT 读本地文件**：非 `http`/`https`/`about` 的 scheme 在 `decidePolicyFor` 里取消
//     并给出中文提示；本文件不出现那两个本地文件入口符号（禁用符号，出现即被门禁拒）。
//  3. **不新开窗口**：`createWebViewWith` 返回 nil，`target=_blank` 在同一个 webview 里加载。
//
//  ## 三件功能各自的落点
//
//  - **A 多标签页**：`BrowserTab` + `BrowserModel.tabs`；tab 条用 Kit 的 `KitTabBar` 自绘，
//    状态点 加载中 ⇒ `.idle`、已加载完 ⇒ `.active`（不用 `.none` 冒充）。
//  - **B 保存当前网页**：面板只上行意图 `host.dispatch("save", ["url":…, "title":…])`，
//    落盘在服务端 `ui.py`（面板 MUST NOT 自己落盘 / 发请求）；已存清单从 `data.bookmarks` 读回。
//  - **C 元素选择**：注入脚本回传 `{selector, text, tagPath, rect}`，结果**只**写
//    `NSPasteboard.general` 并在面板内显示摘要 —— 纯本地，不进 `data` 契约。
//
//  颜色只经 `host.panelColor(…)` 取；尺寸只经 `host.metric(…)` 取。MUST NOT 写字面色值 / 字号 / 像素。

import AppKit
import BotChatKit
import Observation
import SwiftUI
import WebKit

// MARK: - 入口

struct BrowserEntry: PanelEntry {
    static func makeInstance(host: PanelHost) -> PanelInstance {
        MainActor.assumeIsolated { BrowserPanel(host: host) }
    }
}

@_cdecl("botchat_panel_entry")
public func browserPanelEntry(_ hostRaw: UnsafeMutableRawPointer) -> UnsafeMutableRawPointer? {
    botchatPanelInstance(BrowserEntry.self, hostRaw)
}

// MARK: - 文案

private enum BrowserCopy {
    static let home = "https://example.com/"
    static let addressPlaceholder = "输入网址（只支持 http / https）"
    static let addressLabel = "网址"

    // 工具栏
    static let backSymbol = "chevron.backward"
    static let backLabel = "后退"
    static let forwardSymbol = "chevron.forward"
    static let forwardLabel = "前进"
    static let reloadSymbol = "arrow.clockwise"
    static let reloadLabel = "重新加载"
    static let homeSymbol = "house"
    static let homeLabel = "主页"

    // 标签页
    static let untitledTab = "新标签页"
    static let newTabSymbol = "plus"
    static let newTabLabel = "新建标签页"
    static let closeTabSymbol = "xmark"
    static let closeTabLabel = "关闭当前标签页"
    static let tabStatusLoading = "加载中"
    static let tabStatusDone = "已加载"

    // 保存本页 / 已存清单（节点 id 与实参键与服务端 `ui.py` 逐字一致）
    static let saveSymbol = "square.and.arrow.down"
    static let saveLabel = "保存本页"
    static let saveNode = "save"
    static let removeNode = "remove"
    static let urlKey = "url"
    static let titleKey = "title"
    static let idKey = "id"
    static let bookmarksCaption = "已存网页"
    static let removeBookmarkSymbol = "trash"
    static func removeBookmarkLabel(_ title: String) -> String { "删除「\(title)」" }

    // 元素选择
    static let pickSymbol = "cursorarrow.rays"
    static let pickLabel = "选取元素"
    static let pickStopLabel = "退出元素选择"
    static let pickEntered = "元素选择已开启：鼠标移到页面上，点一下即复制元素路径（Esc 取消）"
    static let pickStopped = "已退出元素选择"
    static let pickCancelled = "已取消选取"
    static let pickInterrupted = "页面跳转或换了标签页，元素选择已退出"
    static let pickFailedPrefix = "元素选择失败："
    static let copyFailed = "复制失败：系统剪贴板拒绝写入"
    static func pickSummary(_ pick: BrowserPick) -> String {
        let text = pick.text.isEmpty ? "（无文本）" : pick.text
        return "已复制 \(pick.selector)    |    \(text)"
    }

    // 状态行
    static let emptyTitle = "还没有加载任何页面"
    static let forbidden = "只允许 http / https 地址；本地文件与其它协议已被拒绝"
    static let failedPrefix = "加载失败："
    static let visitedPrefix = "已加载"
    static let visitedSuffix = "页"
    static let lastPrefix = "最近打开："
    /// 交互节点 id：与服务端 `ui.py` 的 `payload.get("nodeId") == "commit"` 逐字一致。
    static let commitNode = "commit"
    /// 元素拾取的回传通道名（webview 的 `userContentController` 按这个名字注册处理器）。
    static let pickMessageName = "botchatPick"
}

/// 允许导航的 scheme 白名单（契约第 2 条边界的唯一判定点）。
private enum BrowserScheme {
    static let allowed: Set<String> = ["http", "https", "about"]

    /// 归一化用户输入：允许省略 scheme（补 `https://`），其余原样解析。
    static func normalize(_ raw: String) -> URL? {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }
        let candidate = trimmed.contains("://") ? trimmed : "https://" + trimmed
        guard let url = URL(string: candidate) else { return nil }
        return isAllowed(url) ? url : nil
    }

    static func isAllowed(_ url: URL) -> Bool {
        guard let scheme = url.scheme?.lowercased() else { return false }
        return allowed.contains(scheme)
    }
}

// MARK: - 标签页

/// 一个标签页：**自己持有一个 `WKWebView`**（切页不销毁它，滚动位置与登录态因此都在）。
///
/// `@Observable` ⇒ 字段一变视图就重绘，不需要换根视图（换根视图会重建 webview）。
@MainActor
@Observable
final class BrowserTab {
    let id: String
    let webView: WKWebView
    var addressText: String = ""
    var pageTitle: String = ""
    var isLoading: Bool = false
    var canGoBack: Bool = false
    var canGoForward: Bool = false
    /// 本页是否正处在元素拾取模式（只对「当时那个页面」有效）。
    var isPicking: Bool = false
    /// 每个标签页**独立**的首跳标记：`update` 每次交互后都会重入，重复起跳会把用户正在看的页面顶掉。
    var didLoadHome: Bool = false

    init(id: String, webView: WKWebView) {
        self.id = id
        self.webView = webView
    }

    var urlText: String { webView.url?.absoluteString ?? "" }

    /// tab 条标题：页面标题为空时给「新标签页」，MUST NOT 显示空段。
    var displayTitle: String { pageTitle.isEmpty ? BrowserCopy.untitledTab : pageTitle }

    /// 状态点映射：加载中 ⇒ `.idle`（淡点＝背后还没有内容），已加载完 ⇒ `.active`。
    /// MUST NOT 用 `.none` 冒充 —— `.none` 的语义是「不画点」。
    var status: KitTabItemStatus { isLoading ? .idle : .active }

    /// 重复注入 / 重复清理都不会报错（脚本自带幂等），失败只是让本条提示不落地。
    func clearPickScript() {
        webView.evaluateJavaScript(BrowserPickerScript.uninstall) { _, _ in }
    }
}

// MARK: - 已存网页（B）

/// `data.bookmarks[]` 的一行：`{"id","url","title","savedAt"}`。
struct BrowserBookmark: Identifiable, Equatable {
    let id: String
    let url: String
    let title: String
    let savedAt: String

    init(_ payload: PanelData) {
        let rawID = payload.string("id")
        url = payload.string("url")
        title = payload.string("title")
        savedAt = payload.string("savedAt")
        // 服务端没给 id 时退回 url：`ForEach` 要的标识必须唯一，空串会让整列串行。
        id = rawID.isEmpty ? url : rawID
    }

    var displayTitle: String { title.isEmpty ? url : title }
}

// MARK: - 拾取结果（C）

/// 注入脚本回传的一次选择结果。
struct BrowserPick: Equatable {
    let selector: String
    let text: String
    let tagPath: String
    /// 已四舍五入成整数的 `getBoundingClientRect()`，形如 `12,340 220x36`。
    let rect: String

    /// 解 JS 回传的字典。形状不对（缺 `selector`）⇒ nil。
    init?(body: Any) {
        guard let dict = body as? [String: Any] else { return nil }
        guard let selector = dict["selector"] as? String, !selector.isEmpty else { return nil }
        self.selector = selector
        text = dict["text"] as? String ?? ""
        tagPath = dict["tagPath"] as? String ?? selector
        let box = dict["rect"] as? [String: Any] ?? [:]
        let x = (box["x"] as? NSNumber)?.intValue ?? 0
        let y = (box["y"] as? NSNumber)?.intValue ?? 0
        let width = (box["width"] as? NSNumber)?.intValue ?? 0
        let height = (box["height"] as? NSNumber)?.intValue ?? 0
        rect = "\(x),\(y) \(width)x\(height)"
    }

    /// 取消信号：脚本在 Esc 时回 `{cancelled: true}`（不是失败，是用户主动退出）。
    static func isCancelled(_ body: Any) -> Bool {
        guard let dict = body as? [String: Any] else { return false }
        return (dict["cancelled"] as? NSNumber)?.boolValue ?? false
    }
}

// MARK: - 注入脚本（C 的唯一 JS 面）

/// 元素拾取的两段 JS：`install` 装监听并**同步**返回字符串，`uninstall` 拆监听。
///
/// ## 为什么走 message handler，而不是取 JS 的返回值（实测，别改回去）
///
/// - `evaluateJavaScript` **取不到** Promise：回调里是 `WKErrorDomain 5
///   "JavaScript execution returned a result of an unsupported type"`。
/// - `callAsyncJavaScript` 会**真的等待** Promise：用户点中之前不回调。更糟的是页面一旦导航，
///   等待中的 Promise 既 resolve 也不回调 —— 实测等到 15 秒超时仍无回调，等于把这次拾取永久
///   挂在半空。
///
/// 所以装监听必须**立即返回**，结果从 `window.webkit.messageHandlers.botchatPick` 异步回传
/// （实测：点一下即收到 `{selector, text, tagPath, rect}`，Esc 收到 `{cancelled: 1}`）。
///
/// ## 幂等 / CSP
///
/// - 装脚本开头先调上一次留下的 `detach()`，所以**重复注入不叠加监听**（实测重复注入两次后
///   页面里高亮框恒为 1 个）；`uninstall` 与它共用同一份拆除语义，在没注入过的页面上执行也安全。
/// - 只走页面内注入的执行体，不插 `<script>` 元素 ⇒ 不受页面 `script-src` 约束。
private enum BrowserPickerScript {
    /// 装监听：hover 高亮，点击取消默认行为并回传结果，Esc 取消。
    static let install = """
    (function () {
        var KEY = "__botchatPick";
        var MARK = "data-botchat-pick";
        var previous = window[KEY];
        if (previous && typeof previous.detach === "function") { previous.detach(); }

        var doc = document;
        var box = doc.createElement("div");
        box.setAttribute(MARK, "highlight");
        // 这是**被注入页面**的描边样式，不是面板面色：页面 CSS 没有主题通道，只能写字面量颜色
        // （面板自身的取色仍只走 host.panelColor）。
        box.style.cssText = "position:fixed;left:0;top:0;width:0;height:0;z-index:2147483647;"
            + "pointer-events:none;display:none;border:2px solid rgb(47,111,237);"
            + "background:rgba(47,111,237,0.12);border-radius:2px";
        doc.documentElement.appendChild(box);

        function esc(value) { return window.CSS.escape(String(value)); }

        function isUnique(candidate) {
            try { return doc.querySelectorAll(candidate).length === 1; } catch (err) { return false; }
        }

        function hasClassOrID(part) { return part.indexOf(".") >= 0 || part.indexOf("#") >= 0; }

        // 同父下同标签兄弟超过一个时才补 `:nth-of-type(n)`（唯一的标签不叠噪声）。
        function ofTypeIndex(el) {
            var parent = el.parentElement;
            if (!parent) { return 0; }
            var same = [];
            for (var i = 0; i < parent.children.length; i += 1) {
                if (parent.children[i].tagName === el.tagName) { same.push(parent.children[i]); }
            }
            return same.length > 1 ? same.indexOf(el) + 1 : 0;
        }

        function segment(el) {
            var tag = el.tagName.toLowerCase();
            var classes = "";
            for (var i = 0; i < el.classList.length && i < 2; i += 1) {
                classes += "." + esc(el.classList[i]);
            }
            var index = ofTypeIndex(el);
            return tag + classes + (index > 0 ? ":nth-of-type(" + index + ")" : "");
        }

        function anchorSegment(node) {
            var tag = node.tagName.toLowerCase();
            if (node.id) {
                var byID = "#" + esc(node.id);
                return isUnique(byID) ? byID : tag + byID;
            }
            var classes = "";
            for (var i = 0; i < node.classList.length && i < 2; i += 1) {
                classes += "." + esc(node.classList[i]);
            }
            return tag + classes;
        }

        // 退化链第 3 档：祖先链上前两档（id / class）锚定出的组合，一旦唯一就收。
        function anchorChain(el) {
            var parts = [];
            var node = el;
            while (node && node.nodeType === 1 && node !== doc.documentElement) {
                parts.unshift(anchorSegment(node));
                var anchored = false;
                for (var i = 0; i < parts.length; i += 1) {
                    if (hasClassOrID(parts[i])) { anchored = true; }
                }
                if (anchored && isUnique(parts.join(" > "))) { return parts.join(" > "); }
                node = node.parentElement;
            }
            return "";
        }

        // 可读的祖先路径：`main > div.list > span:nth-of-type(2)`。
        function readablePath(el) {
            var parts = [];
            var node = el;
            while (node && node.nodeType === 1 && node !== doc.documentElement) {
                parts.unshift(segment(node));
                node = node.parentElement;
            }
            return parts.join(" > ");
        }

        // 唯一性优先的 selector：`#id` -> 稳定属性 -> 祖先 .class 组合 -> `:nth-of-type(n)` 兜底。
        function selectorOf(el) {
            if (!el || el.nodeType !== 1) { return ""; }
            if (el.id) {
                var byID = "#" + esc(el.id);
                if (isUnique(byID)) { return byID; }
            }
            // 属性值 MUST 加引号：`[data-testid=mid]` 只在值是合法 CSS 标识符时成立，而真实页面的
            // `data-testid` 常有空格 / 冒号 / 斜杠（`row 3` / `a:b`），不加引号会造出**非法选择器**，
            // `querySelectorAll` 直接抛错（实测：那一刻 `isUnique` 只能返回 false，唯一性判定静默失效）。
            // 引号取单引号常量：CSS 里双引号不需要转义，所以只剔掉值里的单引号（与分隔符同类，
            // 留着必然造出非法选择器），双引号原样保留 —— 少剔一个字符就多一批值能真正命中。
            var QUOTE = String.fromCharCode(39);
            var attrs = ["data-testid", "data-test", "data-qa", "data-cy", "name", "aria-label", "placeholder"];
            for (var i = 0; i < attrs.length; i += 1) {
                var value = el.getAttribute(attrs[i]);
                if (!value) { continue; }
                var quoted = value.split(QUOTE).join("");
                if (!quoted) { continue; }
                var candidate = el.tagName.toLowerCase() + "[" + attrs[i] + "=" + QUOTE + quoted + QUOTE + "]";
                if (isUnique(candidate)) { return candidate; }
            }
            var chain = anchorChain(el);
            if (chain) { return chain; }
            var parts = [];
            var node = el;
            while (node && node.nodeType === 1 && node !== doc.documentElement) {
                parts.unshift(segment(node));
                if (isUnique(parts.join(" > "))) { return parts.join(" > "); }
                node = node.parentElement;
            }
            return parts.join(" > ");
        }

        function paint(target) {
            if (!target || target.nodeType !== 1) { box.style.display = "none"; return; }
            var frame = target.getBoundingClientRect();
            box.style.display = "block";
            box.style.left = frame.left + "px";
            box.style.top = frame.top + "px";
            box.style.width = Math.max(frame.width, 0) + "px";
            box.style.height = Math.max(frame.height, 0) + "px";
        }

        function detach() {
            doc.removeEventListener("mousemove", onMove, true);
            doc.removeEventListener("click", onClick, true);
            doc.removeEventListener("keydown", onKey, true);
            if (box.parentNode) { box.parentNode.removeChild(box); }
            if (window[KEY] === holder) { window[KEY] = null; }
        }

        function send(payload) {
            var handlers = window.webkit && window.webkit.messageHandlers;
            var bridge = handlers && handlers.botchatPick;
            if (bridge) { bridge.postMessage(payload); }
        }

        function onMove(event) { paint(event.target); }

        function onKey(event) {
            if (event.key !== "Escape") { return; }
            event.preventDefault();
            detach();
            send({ cancelled: true });
        }

        function onClick(event) {
            var target = event.target;
            event.preventDefault();
            event.stopPropagation();
            if (event.stopImmediatePropagation) { event.stopImmediatePropagation(); }
            var frame = target.getBoundingClientRect();
            var text = (target.innerText || target.textContent || "").replace(/\\s+/g, " ").trim();
            var result = {
                selector: selectorOf(target),
                text: text.slice(0, 200),
                tagPath: readablePath(target),
                rect: {
                    x: Math.round(frame.left),
                    y: Math.round(frame.top),
                    width: Math.round(frame.width),
                    height: Math.round(frame.height)
                }
            };
            detach();
            send(result);
        }

        var holder = { detach: detach };
        window[KEY] = holder;
        doc.addEventListener("mousemove", onMove, true);
        doc.addEventListener("click", onClick, true);
        doc.addEventListener("keydown", onKey, true);
        return "installed";
    })();
    """

    /// 拆监听 + 清掉残留高亮框。重复执行、在没注入过的页面上执行都安全。
    static let uninstall = """
    (function () {
        var KEY = "__botchatPick";
        var current = window[KEY];
        if (current && typeof current.detach === "function") { current.detach(); }
        var marks = document.querySelectorAll("[data-botchat-pick]");
        for (var i = 0; i < marks.length; i += 1) {
            if (marks[i].parentNode) { marks[i].parentNode.removeChild(marks[i]); }
        }
        return "cleaned";
    })();
    """
}

// MARK: - 状态

/// 面板可见状态：标签页数组 + 从 `data` 读回的那几项 + 三条状态文案。
///
/// `@Observable` ⇒ 改字段即重绘，**不需要**换根视图（换根视图会重建 webview）。
@MainActor
@Observable
final class BrowserModel {
    var tabs: [BrowserTab] = []
    var activeTabID: String = ""
    var home: String = BrowserCopy.home
    var visited: Int = 0
    var lastUrl: String = ""
    var lastTitle: String = ""
    /// 面板「允许什么」：scheme 越界时用它当提示（服务端给了就用服务端那句，两边同一口径）。
    var boundary: String = ""
    /// 未授权文件系统时服务端会明说「重启即丢」—— 必须让用户看见。
    var permissionHint: String = ""
    var notice: String = ""
    var bookmarks: [BrowserBookmark] = []
    /// 加载失败（`KitNotice` danger 档）。
    var failureText: String?
    /// 元素选择的一行结果 / 说明（成功与取消都走这条，危险的才走 `failureText`）。
    var pickNote: String?

    private let host: PanelHost
    private var nextTabNumber = 1

    /// 面板实例。webview 的 delegate 只能是 `NSObject` 子类，由它充当；
    /// 这里**必须弱引用**：`panel → hosting → 视图 → model` 已是一条强链，再强引用就成环。
    weak var panel: BrowserPanel?

    init(host: PanelHost) {
        self.host = host
    }

    // MARK: 派生

    var activeTab: BrowserTab? { tabs.first { $0.id == activeTabID } ?? tabs.first }

    var tabItems: [KitTabItem] {
        tabs.map { tab in
            KitTabItem(id: tab.id, title: tab.displayTitle, iconName: "globe", status: tab.status)
        }
    }

    var activeAddress: String { activeTab?.addressText ?? "" }

    var isPicking: Bool { activeTab?.isPicking ?? false }

    var isLoading: Bool { activeTab?.isLoading ?? false }

    // MARK: 数据（幂等：只写字段，不碰 webview、不换根视图）

    func apply(_ payload: PanelData) {
        home = payload.string("home", home)
        visited = payload.int("visited")
        lastUrl = payload.string("lastUrl")
        lastTitle = payload.string("lastTitle")
        boundary = payload.string("boundary")
        permissionHint = payload.string("permissionHint")
        notice = payload.string("notice")
        bookmarks = payload.rows("bookmarks").map(BrowserBookmark.init)
    }

    // MARK: 标签页

    /// 建一个空白标签页（**不导航**）。导航 delegate 由实例在 `attach(_:)` 接上，拾取回传通道
    /// 在这里接上（每个 webview 都要有自己的 `WKUserContentController`）。
    private func makeTab() -> BrowserTab {
        let configuration = WKWebViewConfiguration()
        // 边界 1：JS 不关（用户裁定的三条之一）。想收紧就改这一行，别在文档里另立一套口径。
        configuration.defaultWebpagePreferences.allowsContentJavaScript = true
        // 拾取回传通道：`WKUserContentController` 会**强持有**处理器，而面板经视图持有着
        // webview —— 直接把面板注册进去就是一条永不解开的环（面板/页面永不释放）。故经一个
        // 只持弱引用的桥接器转发。
        let content = WKUserContentController()
        let bridge = BrowserPickBridge(panel: panel)
        content.add(bridge, name: BrowserCopy.pickMessageName)
        configuration.userContentController = content
        let webView = WKWebView(frame: .zero, configuration: configuration)
        let tab = BrowserTab(id: "tab-\(nextTabNumber)", webView: webView)
        nextTabNumber += 1
        return tab
    }

    func addTab(activating: Bool) -> BrowserTab {
        let tab = makeTab()
        tabs.append(tab)
        if activating || activeTabID.isEmpty {
            activeTabID = tab.id
        }
        return tab
    }

    /// 关一个标签页。**永远不允许空列表**：关到最后一个时不是「留个空壳」，而是补一个新的空白页
    /// —— 理由是同一条纪律的两面：面板没有「零标签页」这个态可画（工具栏的按钮全落在某一页上），
    /// 禁止关闭最后一页则会让「关闭」在唯一那页上无声失效（更差的可发现性）。
    func closeTab(_ id: String) {
        guard let index = tabs.firstIndex(where: { $0.id == id }) else { return }
        let closing = tabs[index]
        if closing.isPicking { closing.clearPickScript() }
        tabs.remove(at: index)
        let wasActive = activeTabID == id
        if tabs.isEmpty {
            let replacement = addTab(activating: true)
            host.log("关掉最后一个标签页，已补一个新的空白页 \(replacement.id)")
            return
        }
        if wasActive {
            // 选中被关的那页 ⇒ 回落到相邻页（优先右侧，越界则取新的最后一个）。
            activeTabID = tabs[min(index, tabs.count - 1)].id
        }
    }

    /// 切页：**只换挂上去的那个实例**，旧页的 webview 原样留着（滚动位置与登录态都在）。
    /// 拾取模式是「对某一页的一次动作」，换页即退出（脚本同步拆掉）。
    func selectTab(_ id: String) {
        guard id != activeTabID else { return }
        if let leaving = activeTab, leaving.isPicking {
            leaving.isPicking = false
            leaving.clearPickScript()
            pickNote = BrowserCopy.pickInterrupted
        }
        activeTabID = id
        pickNote = nil
        failureText = nil
    }

    // MARK: 导航（唯一入口，全部走 scheme 白名单）

    func navigate(_ tab: BrowserTab, to url: URL) {
        failureText = nil
        tab.addressText = url.absoluteString
        tab.webView.load(URLRequest(url: url))
    }

    /// 首跳：每个标签页**自己**只起跳一次（`update` 会反复重入）。
    func loadHomeIfNeeded(_ tab: BrowserTab) {
        guard !tab.didLoadHome, let url = BrowserScheme.normalize(home) else { return }
        tab.didLoadHome = true
        navigate(tab, to: url)
    }

    // MARK: 上报

    /// scheme 越界 / 其它需要用户知道但不致命的提示。
    func report(_ message: String) {
        failureText = message
        if let tab = activeTab { tab.isLoading = false }
        host.log(message)
    }

    /// 保存本页：**只上行意图**，落盘在服务端 `ui.py`；面板不碰盘、不发请求。
    func saveActivePage() {
        guard let tab = activeTab else { return }
        let url = tab.urlText
        guard !url.isEmpty else {
            report(BrowserCopy.failedPrefix + "这一页还没有地址，先打开一个网页")
            return
        }
        host.dispatch(
            BrowserCopy.saveNode,
            [BrowserCopy.urlKey: url, BrowserCopy.titleKey: tab.pageTitle] as NSDictionary
        )
    }

    func removeBookmark(_ bookmark: BrowserBookmark) {
        host.dispatch(
            BrowserCopy.removeNode,
            [BrowserCopy.idKey: bookmark.id] as NSDictionary
        )
    }

    /// 点已存清单的一行 ⇒ 当前标签页导航到该 url（**不新开**标签页：清单是导航目标，不是入口）。
    func openBookmark(_ bookmark: BrowserBookmark) {
        guard let tab = activeTab, let url = BrowserScheme.normalize(bookmark.url) else {
            report(BrowserCopy.forbidden)
            return
        }
        if tab.isPicking {
            tab.isPicking = false
            tab.clearPickScript()
        }
        navigate(tab, to: url)
    }
}

// MARK: - 元素选择命令（C）

/// 拾取模式的开 / 关 / 回包处理。放在 model 的扩展里：webview 的命令与状态是同一件事，
/// 但**不碰** SwiftUI（视图只读状态）。
extension BrowserModel {
    /// 进入拾取模式：对**当前**标签页注入一次监听。注入失败只影响本次拾取。
    func beginElementPick() {
        guard let tab = activeTab else { return }
        guard tab.webView.url != nil else {
            report(BrowserCopy.pickFailedPrefix + "这一页还没有加载完成")
            return
        }
        failureText = nil
        tab.isPicking = true
        pickNote = BrowserCopy.pickEntered
        tab.webView.evaluateJavaScript(BrowserPickerScript.install) { [weak self] _, error in
            guard let self else { return }
            guard let error else { return }
            // 页面可能禁了 JS，或注入被取消：如实说明，并把模式退回去（不让面板停在「假装在选」）。
            if let tab = self.activeTab, tab.isPicking {
                tab.isPicking = false
                tab.clearPickScript()
            }
            self.report(BrowserCopy.pickFailedPrefix + error.localizedDescription)
        }
        host.log("元素选择已开启：\(tab.urlText)")
    }

    /// 退出拾取模式：拆监听 + 清高亮框。
    func endElementPick(noting note: String?) {
        guard let tab = activeTab, tab.isPicking else { return }
        tab.isPicking = false
        tab.clearPickScript()
        pickNote = note
    }

    /// 切换：按钮的唯一动作。
    func toggleElementPick() {
        if isPicking {
            endElementPick(noting: BrowserCopy.pickStopped)
        } else {
            beginElementPick()
        }
    }

    /// 页面回包（`WKScriptMessageHandler` 转发进来）。
    func handlePickMessage(_ body: Any) {
        guard let tab = activeTab else { return }
        if BrowserPick.isCancelled(body) {
            tab.isPicking = false
            pickNote = BrowserCopy.pickCancelled
            return
        }
        guard let pick = BrowserPick(body: body) else { return }
        tab.isPicking = false
        if writeToPasteboard(pick.selector) {
            pickNote = BrowserCopy.pickSummary(pick)
            host.log("已复制元素路径：\(pick.selector)（\(pick.tagPath)）")
        } else {
            // 写失败必须可见：MUST NOT 静默成功。
            pickNote = nil
            report(BrowserCopy.copyFailed)
        }
    }

    /// 结果**只**进系统剪贴板（清空后 setString）。返回是否写成功。
    private func writeToPasteboard(_ text: String) -> Bool {
        let pasteboard = NSPasteboard.general
        pasteboard.clearContents()
        return pasteboard.setString(text, forType: .string)
    }
}

// MARK: - 实例

/// 面板实例。三件事：持有宿主视图与模型、当 webview 的 delegate、把 `update` 收成「只改模型」。
@MainActor
final class BrowserPanel: NSObject, PanelInstance, WKNavigationDelegate, WKUIDelegate {
    private let host: PanelHost
    private let model: BrowserModel
    private let hosting: NSHostingView<AnyView>

    init(host: PanelHost) {
        self.host = host
        let model = BrowserModel(host: host)
        self.model = model
        self.hosting = NSHostingView(
            rootView: AnyView(BrowserView(host: host, model: model).panelKitRoot(host))
        )
        super.init()
        model.panel = self
        // 起一个空白页：面板一亮就该有可操作的对象，而不是等第一帧数据。
        let first = model.addTab(activating: true)
        attach(first)
        host.log("浏览器面板已创建")
    }

    var rootView: NSView { hosting }

    /// 只更新模型，**不动** `hosting.rootView`、**不动**任何 `webView`。
    func update(data: NSDictionary) {
        model.apply(PanelData(data))
        if let tab = model.activeTab {
            model.loadHomeIfNeeded(tab)
        }
    }

    // MARK: webview 接线

    private func attach(_ tab: BrowserTab) {
        tab.webView.navigationDelegate = self
        tab.webView.uiDelegate = self
    }

    // MARK: 元素拾取回包（由 `BrowserPickBridge` 转发进来）

    func handlePickMessage(_ message: WKScriptMessage) {
        guard message.name == BrowserCopy.pickMessageName else { return }
        model.handlePickMessage(message.body)
    }

    // MARK: WKNavigationDelegate

    func webView(_ webView: WKWebView, didStartProvisionalNavigation navigation: WKNavigation!) {
        guard let tab = tab(of: webView) else { return }
        tab.isLoading = true
        // 导航一开始就退出拾取：旧页的监听活不到新页，留着按钮在「已开启」是假状态。
        if tab.isPicking {
            tab.isPicking = false
            tab.clearPickScript()
            model.pickNote = BrowserCopy.pickInterrupted
        }
        // 只清「用户正在看的那一页」的旧错误：后台标签页开始加载不该顶掉当前页的提示。
        if tab.id == model.activeTabID {
            model.failureText = nil
        }
    }

    /// 边界 2 的唯一落点：不白名单的 scheme 一律取消并说明原因。
    func webView(
        _ webView: WKWebView,
        decidePolicyFor navigationAction: WKNavigationAction
    ) async -> WKNavigationActionPolicy {
        guard let url = navigationAction.request.url else { return .cancel }
        if BrowserScheme.isAllowed(url) { return .allow }
        model.report(BrowserCopy.forbidden)
        return .cancel
    }

    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
        guard let tab = tab(of: webView) else { return }
        sync(tab)
        tab.isLoading = false
        // 活体探针：告诉服务端「又加载完一页」，回包里的计数变了就说明往返真的走通了。
        host.dispatch(
            BrowserCopy.commitNode,
            [
                BrowserCopy.urlKey: webView.url?.absoluteString ?? "",
                BrowserCopy.titleKey: webView.title ?? "",
            ] as NSDictionary
        )
    }

    func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) {
        fail(webView, error)
    }

    func webView(
        _ webView: WKWebView,
        didFailProvisionalNavigation navigation: WKNavigation!,
        withError error: Error
    ) {
        fail(webView, error)
    }

    /// 边界 3：`target=_blank` / `window.open` 不新开窗口，改成在同一个 webview 里加载。
    func webView(
        _ webView: WKWebView,
        createWebViewWith configuration: WKWebViewConfiguration,
        for navigationAction: WKNavigationAction,
        windowFeatures: WKWindowFeatures
    ) -> WKWebView? {
        if let url = navigationAction.request.url, BrowserScheme.isAllowed(url) {
            webView.load(URLRequest(url: url))
        }
        return nil
    }

    // MARK: 内部

    /// 按实例找回它的标签页（webview 是导航的事实源，面板是它的容器）。
    private func tab(of webView: WKWebView) -> BrowserTab? {
        model.tabs.first { $0.webView === webView }
    }

    private func fail(_ webView: WKWebView, _ error: Error) {
        guard let tab = tab(of: webView) else { return }
        tab.isLoading = false
        // 只有「用户正在看的那一页」的失败才占状态行：后台标签页的失败不该顶掉当前页的提示。
        if tab.id == model.activeTabID {
            model.failureText = BrowserCopy.failedPrefix + error.localizedDescription
        }
        host.log(BrowserCopy.failedPrefix + error.localizedDescription)
    }

    /// 把 webview 的真实状态同步进它的标签页（**唯一**方向：webview 是导航的事实源）。
    private func sync(_ tab: BrowserTab) {
        let view = tab.webView
        tab.canGoBack = view.canGoBack
        tab.canGoForward = view.canGoForward
        tab.pageTitle = view.title ?? ""
        if let current = view.url?.absoluteString {
            tab.addressText = current
        }
    }
}

// MARK: - 视图

/// 面板视图：tab 条 + 动作行 + 地址栏 + 网页 + 提示行 + 状态行。
///
/// 整个视图是**无状态**的（状态全在 `BrowserModel` / `BrowserTab` 里）：`@Observable` 的字段一变
/// SwiftUI 自己重绘，根视图与 webview 都不重建。
struct BrowserView: View {
    let host: PanelHost
    let model: BrowserModel

    @Environment(\.kitPalette) private var palette

    var body: some View {
        VStack(alignment: .leading, spacing: host.metric("spacing.s")) {
            tabBar
            toolbar
            notices
            content
            statusLine
        }
        .padding(host.metric("spacing.m"))
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        // 整块底色与聊天主区同角色（`bg.canvas`）：面板贴在主区旁边，底色不一致会显出一条接缝。
        .background(palette.color(.bgCanvas))
    }

    // MARK: A 标签页

    /// tab 条：`KitTabBar` 承载切换，右侧两枚按钮管新建 / 关闭。
    ///
    /// `selection` 绑到 `activeTabID`（不是本地 `@State`）：选中页是模型的一部分，
    /// 关页 / 新建都要能被这条绑定读到。
    private var tabBar: some View {
        HStack(spacing: host.metric("spacing.xs")) {
            KitTabBar(
                items: model.tabItems,
                selection: Binding(
                    get: { model.activeTabID },
                    set: { model.selectTab($0) }
                ),
                size: .compact
            )
            Spacer(minLength: 0)
            KitButton(icon: BrowserCopy.newTabSymbol, label: BrowserCopy.newTabLabel) {
                let tab = model.addTab(activating: true)
                model.loadHomeIfNeeded(tab)
            }
            // 关闭**恒可用**：`closeTab` 在关掉最后一页时补一个新的空白页（见那里的注释）。
            // 这里若加 `.disabled(tabs.count <= 1)`，就会变成「唯一那页上按钮静默失效」——
            // 与「补一页」的选择互相矛盾，且用户看不到任何理由。
            KitButton(icon: BrowserCopy.closeTabSymbol, label: BrowserCopy.closeTabLabel) {
                guard let active = model.activeTab else { return }
                model.closeTab(active.id)
            }
        }
    }

    // MARK: 工具栏

    /// 导航按钮 + 地址栏 + 保存本页 + 选取元素。
    private var toolbar: some View {
        HStack(spacing: host.metric("spacing.xs")) {
            KitButton(icon: BrowserCopy.backSymbol, label: BrowserCopy.backLabel) {
                guard let tab = model.activeTab, tab.webView.canGoBack else { return }
                tab.webView.goBack()
            }
            .disabled(!(model.activeTab?.canGoBack ?? false))
            KitButton(icon: BrowserCopy.forwardSymbol, label: BrowserCopy.forwardLabel) {
                guard let tab = model.activeTab, tab.webView.canGoForward else { return }
                tab.webView.goForward()
            }
            .disabled(!(model.activeTab?.canGoForward ?? false))
            KitButton(icon: BrowserCopy.reloadSymbol, label: BrowserCopy.reloadLabel) {
                model.activeTab?.webView.reload()
            }
            KitButton(icon: BrowserCopy.homeSymbol, label: BrowserCopy.homeLabel) {
                guard let tab = model.activeTab, let url = BrowserScheme.normalize(model.home) else {
                    return
                }
                model.navigate(tab, to: url)
            }
            addressField
            KitButton(icon: BrowserCopy.saveSymbol, label: BrowserCopy.saveLabel) {
                model.saveActivePage()
            }
            KitButton(
                icon: BrowserCopy.pickSymbol,
                label: model.isPicking ? BrowserCopy.pickStopLabel : BrowserCopy.pickLabel,
                tone: model.isPicking ? .brand : .neutral
            ) {
                model.toggleElementPick()
            }
        }
    }

    /// 地址栏回车即导航；地址存模型（`webView.url` 仍是导航的事实源，两者在 `didFinish` 对齐）。
    private var addressField: some View {
        KitInput(
            Binding(
                get: { model.activeAddress },
                set: { model.activeTab?.addressText = $0 }
            ),
            placeholder: BrowserCopy.addressPlaceholder,
            kind: .text,
            leadingSymbol: "globe",
            accessibilityLabel: BrowserCopy.addressLabel,
            onSubmit: { submitAddress() }
        )
    }

    private func submitAddress() {
        guard let tab = model.activeTab else { return }
        guard let url = BrowserScheme.normalize(tab.addressText) else {
            model.report(model.boundary.isEmpty ? BrowserCopy.forbidden : model.boundary)
            return
        }
        model.navigate(tab, to: url)
    }

    // MARK: 提示行

    /// 四类提示的分工：`permissionHint` / `notice`（服务端说的）用 warning，
    /// 加载失败与复制失败用 danger，拾取结果是一行普通说明。
    @ViewBuilder private var notices: some View {
        if !model.permissionHint.isEmpty {
            KitNotice(model.permissionHint, severity: .warning)
        }
        if !model.notice.isEmpty {
            KitNotice(model.notice, severity: .warning)
        }
        if let failure = model.failureText {
            KitNotice(failure, severity: .danger)
        }
        if model.isLoading {
            HStack(spacing: host.metric("spacing.xs")) {
                KitProgress(size: .xs)
                Text(BrowserCopy.tabStatusLoading)
                    .kitText(.caption, tone: .fgSecondary)
                Spacer(minLength: 0)
            }
        }
        if let note = model.pickNote {
            Text(note)
                .kitText(.caption, tone: .fgSecondary)
                .lineLimit(3)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    // MARK: 网页 + 已存清单

    private var content: some View {
        VStack(alignment: .leading, spacing: host.metric("spacing.xs")) {
            webArea
            if !model.bookmarks.isEmpty {
                bookmarkList
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }

    /// 只挂当前标签页的 webview。`.id(tab.id)` 让 representable 在换页时**重建**并立刻装上新实例
    /// —— 旧页的 webview 仍由它自己的 `BrowserTab` 强引用着，页面、滚动位置、登录态都不受影响。
    @ViewBuilder private var webArea: some View {
        if let tab = model.activeTab {
            WebViewContainer(webView: tab.webView)
                .id(tab.id)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else {
            KitEmptyState(
                title: BrowserCopy.emptyTitle,
                systemImage: "globe",
                description: BrowserCopy.addressPlaceholder
            )
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    /// 已存清单（B）：点行 ⇒ 当前页导航过去；行尾删除 ⇒ 上行 `remove`。
    private var bookmarkList: some View {
        VStack(alignment: .leading, spacing: host.metric("spacing.xs")) {
            Text(BrowserCopy.bookmarksCaption)
                .kitText(.meta, weight: .semibold, tone: .fgSecondary)
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    ForEach(model.bookmarks) { bookmark in
                        bookmarkRow(bookmark)
                    }
                }
            }
            // `ScrollView` 在滚动轴上是贪心的：给了上限就吃掉上限。这里只留几行的高度。
            .frame(maxHeight: host.metric("row.height") * 3)
        }
    }

    private func bookmarkRow(_ bookmark: BrowserBookmark) -> some View {
        HStack(spacing: host.metric("spacing.s")) {
            Button {
                model.openBookmark(bookmark)
            } label: {
                HStack(spacing: host.metric("spacing.xs")) {
                    Image(systemName: "bookmark")
                        .kitText(.caption, tone: .fgTertiary)
                    Text(bookmark.displayTitle)
                        .kitText(.caption, tone: .fgPrimary)
                        .lineLimit(1)
                    Spacer(minLength: 0)
                }
                // 标题右侧的空白也算这一行：否则「点在文字右边一点」又变成没反应。
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .help(bookmark.url)
            .accessibilityLabel(Text(bookmark.displayTitle))

            KitButton(
                icon: BrowserCopy.removeBookmarkSymbol,
                label: BrowserCopy.removeBookmarkLabel(bookmark.displayTitle)
            ) {
                model.removeBookmark(bookmark)
            }
            .kitButtonEmphasis(.plain)
            .kitButtonSize(.mini)
        }
        .padding(.vertical, host.metric("spacing.xs"))
        .contentShape(Rectangle())
    }

    // MARK: 状态行

    /// 标题 + 「已加载 N 页」+ 最近打开；文本不是 chrome，留在内容区（§十四）。
    private var statusLine: some View {
        HStack(spacing: host.metric("spacing.s")) {
            Text(model.activeTab?.displayTitle ?? BrowserCopy.emptyTitle)
                .kitText(.caption, tone: .fgSecondary)
                .lineLimit(1)
            Spacer(minLength: 0)
            if !model.lastTitle.isEmpty {
                Text(BrowserCopy.lastPrefix + model.lastTitle)
                    .kitText(.annotation, tone: .fgTertiary)
                    .lineLimit(1)
            }
            if model.visited > 0 {
                KitTag(
                    "\(BrowserCopy.visitedPrefix) \(model.visited) \(BrowserCopy.visitedSuffix)",
                    role: .info,
                    glyph: .dot
                )
            }
        }
    }
}

// MARK: - 拾取回传桥

/// 把 `WKScriptMessageHandler` 转给面板，但**只持弱引用**。
///
/// 为什么需要这一层：`WKUserContentController.add(_:name:)` 对处理器是**强持有**，而
/// `panel → hosting → 视图 → model → tabs → webView → configuration → userContentController`
/// 已经是一条强链。把面板自己注册进去就成环，面板与页面都永不释放。桥接器由 webview 配置
/// 持有、只弱引用面板，环因此断开。
@MainActor
final class BrowserPickBridge: NSObject, WKScriptMessageHandler {
    private weak var panel: BrowserPanel?

    init(panel: BrowserPanel?) {
        self.panel = panel
    }

    func userContentController(
        _ controller: WKUserContentController,
        didReceive message: WKScriptMessage
    ) {
        panel?.handlePickMessage(message)
    }
}

/// `WKWebView` 的 SwiftUI 容器。**实例由标签页持有**，这里只负责挂上去 ——
/// 若在 `makeNSView` 里新建 webview，每次视图重建都会白屏重载。
private struct WebViewContainer: NSViewRepresentable {
    let webView: WKWebView

    func makeNSView(context: Context) -> WKWebView { webView }

    func updateNSView(_ nsView: WKWebView, context: Context) {}
}
