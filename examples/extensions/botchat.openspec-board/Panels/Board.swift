//  Board.swift — `botchat.openspec-board` 的原生面板源码（四个视图共用）
//
//  ## 为什么四个视图共用一份源码
//
//  清单里四条 `client.view` 带同一个 `group`，宿主把它们合成**一列带原生页签**
//  （`docs/extension-panel-native.md` §二 / §14.1）。页签按 `host.viewId` 各自渲染一段，
//  故这里只写一份、按 viewId 选段 —— 不复制四份同样的解码层与格式化逻辑。
//
//  ## 三条 UI 纪律（都是踩过的坑）
//
//  1. **不画标题、不画刷新按钮**：宿主 chrome 已经把 `client.view.title`（列头）与
//     `client.view.actions`（刷新）画在同一行，面板再画一次就是双层 header
//     （`ExtensionPanelColumn+Chrome.swift`「一条列只有一条宿主 chrome 行」）。
//  2. **不自绘页签**：页签是宿主的活；自绘会与列头抢行，且每个插件各写一遍。
//  3. **空 data 是「等待」，不是「读不懂」**：首次挂载前宿主推的是 `PanelData([:])`，
//     `status` 是**空串**。它必须落在 `.waiting`，MUST NOT 落进「状态无法识别」——
//     那会把「还没拿到数据」误报成「数据坏了」。
//
//  ## 取数与取色
//
//  数据一律来自 `data`（`botchat.panel/1`），排序与筛选全在本地做，面板不发请求。
//  颜色只经 Kit 角色（或 `host.panelColor`），字号只经 `.kitText`，间距只经 `host.metric`。

import AppKit
import BotChatKit
import Foundation
import SwiftUI

// MARK: - 入口

struct BoardEntry: PanelEntry {
    static func makeInstance(host: PanelHost) -> PanelInstance {
        MainActor.assumeIsolated { BoardPanel(host: host) }
    }
}

/// 宿主按 C 符号取入口（按镜像解析，不按类名查表），故不写固定 ObjC 类名。
@_cdecl("botchat_panel_entry")
public func openspecBoardEntry(_ hostRaw: UnsafeMutableRawPointer) -> UnsafeMutableRawPointer? {
    botchatPanelInstance(BoardEntry.self, hostRaw)
}

// MARK: - 实例

final class BoardPanel: NSObject, PanelInstance {
    private let host: PanelHost
    private let hosting: NSHostingView<AnyView>

    init(host: PanelHost) {
        self.host = host
        // 初始就是 waiting：首次 update 之前不谎称「没有提案」或「状态无法识别」。
        self.hosting = NSHostingView(
            rootView: AnyView(
                BoardView(host: host, model: BoardModel(payload: PanelData([:]))).panelKitRoot(host)
            )
        )
        super.init()
        host.log("OpenSpec 看板已创建（view=\(host.viewId)）")
    }

    var rootView: NSView { hosting }

    /// 只换 `rootView`，MUST NOT 重建 `NSHostingView`：重建会丢滚动位置与展开态。
    /// 同类型赋值让 SwiftUI 复用同一棵树，`@State`（搜索词等）原位保留。
    func update(data: NSDictionary) {
        hosting.rootView = AnyView(
            BoardView(host: host, model: BoardModel(payload: PanelData(data))).panelKitRoot(host)
        )
    }
}

// MARK: - 解码

/// 任务状态四档 + 未知；未知取值原样保留原词，不猜语义、不另立第五档。
enum BoardState: Equatable {
    case done, partial, emptyTasks, none
    case unknown(String)

    init(raw: String) {
        switch raw {
        case "done": self = .done
        case "partial": self = .partial
        case "empty": self = .emptyTasks
        case "none": self = .none
        default: self = .unknown(raw)
        }
    }

    /// 事实档 → 语义角色的唯一映射，不碰具体色值。
    var tagRole: KitTagRole {
        switch self {
        case .done: return .success
        case .partial: return .info
        case .emptyTasks: return .warning
        case .none: return .muted
        case .unknown: return .neutral
        @unknown default: return .neutral
        }
    }

    var text: String {
        switch self {
        case .done: return "已完成"
        case .partial: return "进行中"
        case .emptyTasks: return "无任务"
        case .none: return "不适用"
        case .unknown(let raw): return raw.isEmpty ? "未知" : raw
        @unknown default: return "未知"
        }
    }
}

struct BoardSummary: Equatable {
    let total: Int, archived: Int, done: Int, active: Int, noTasks: Int
    let capabilities: Int, totalTasks: Int, doneTasks: Int

    init(_ payload: PanelData) {
        total = payload.int("total")
        archived = payload.int("archived")
        done = payload.int("done")
        active = payload.int("active")
        noTasks = payload.int("noTasks")
        capabilities = payload.int("capabilities")
        totalTasks = payload.int("totalTasks")
        doneTasks = payload.int("doneTasks")
    }
}

struct BoardChange: Equatable {
    let name: String, created: String
    let done: Int, total: Int, ratio: Double
    let state: BoardState, capabilityCount: Int
    let hasProposal: Bool, hasDesign: Bool, hasTasks: Bool, hasSpecs: Bool
    let capabilities: [String]
    let archived: Bool

    init(_ payload: PanelData) {
        name = payload.string("name")
        created = payload.string("created")
        done = payload.int("done")
        total = payload.int("total")
        ratio = payload.double("ratio")
        state = BoardState(raw: payload.string("state"))
        capabilityCount = payload.int("capabilityCount")
        let has = payload.object("has") ?? PanelData([:])
        hasProposal = has.bool("proposal")
        hasDesign = has.bool("design")
        hasTasks = has.bool("tasks")
        hasSpecs = has.bool("specs")
        capabilities = payload.raw["capabilities"] as? [String] ?? []
        archived = payload.bool("archived")
    }
}

struct BoardBucket: Equatable {
    let date: String, label: String, count: Int

    init(_ payload: PanelData) {
        date = payload.string("date")
        label = payload.string("label")
        count = payload.int("count")
    }
}

struct BoardCapability: Equatable {
    let name: String, count: Int, changes: [String]

    init(_ payload: PanelData) {
        name = payload.string("name")
        count = payload.int("count")
        changes = payload.raw["changes"] as? [String] ?? []
    }
}

struct BoardModel: Equatable {
    enum Shape: Equatable {
        /// 首次 `update` 之前：既不是空也不是不可用，MUST NOT 谎称「没有提案」。
        case waiting
        case ok(BoardSummary, [BoardChange], [BoardBucket], [BoardCapability])
        case empty
        case unavailable(reason: String)
    }

    let shape: Shape
    let root: String
    let generatedAt: String

    init(payload: PanelData) {
        root = payload.string("root")
        generatedAt = payload.string("generatedAt")
        switch payload.string("status") {
        case "ok":
            let summary = BoardSummary(payload.object("summary") ?? PanelData([:]))
            let changes = payload.rows("changes").map(BoardChange.init)
            let timeline = payload.rows("timeline").map(BoardBucket.init)
            let capabilities = payload.rows("capabilities").map(BoardCapability.init)
            shape = .ok(summary, changes, timeline, capabilities)
        case "empty":
            shape = .empty
        case "unavailable":
            // reason 是后端的中文原文；面板不重算、不翻译、不据路径猜测。
            shape = .unavailable(reason: payload.string("reason"))
        case "":
            // 空串 = 宿主还没推过数据（首帧 `PanelData([:])`）。这是**等待**，不是故障：
            // 落进下面的 default 就会把「还没拿到」误报成「数据状态无法识别」。
            shape = .waiting
        default:
            let reason = payload.string("reason")
            shape = .unavailable(reason: reason.isEmpty ? BoardCopy.badStatus : reason)
        }
    }
}

private enum BoardCopy {
    static let waiting = "正在读取…"
    static let emptyTitle = "没有提案"
    static let emptyDetail = "openspec/changes 下没有子目录"
    static let badStatus = "数据状态无法识别"
    static let overviewTitle = "概览"
    static let distTitle = "状态分布"
    static let recentTitle = "最近提案"
    static let changeSearch = "按名称过滤提案"
    static let capabilitySearch = "按名称过滤能力"
    static let filterEmpty = "没有匹配的条目"
    static let timelineEmpty = "没有可聚合的时间线"
    static let capabilityEmpty = "没有被提案引用的能力"
    static let proposalFile = "proposal.md"
    static let designFile = "design.md"
    static let tasksFile = "tasks.md"
    static let specsFile = "specs/"
    // 自绘柱状图的布局常量：内容尺寸，不是控件间距，故不走 host.metric。
    static let plotHeight: CGFloat = 176
    static let plotReserve: CGFloat = 44
    static let barWidth: CGFloat = 22
    static let distributionHeight: CGFloat = 10
}

// MARK: - 根视图（按 host.viewId 选段）

/// 四段共用同一份解码结果，只按当前视图选一段画。
///
/// 为什么不是页签容器：页签由宿主 `client.view.group` 合成（同一列的四个页签各是一个
/// 独立实例），本视图拿到的 `host.viewId` 就是「我是哪一页」。面板自己再画一条页签
/// 等于与宿主列头的页签条重复。
struct BoardView: View {
    let host: PanelHost
    let model: BoardModel

    var body: some View {
        Group {
            switch model.shape {
            case .waiting:
                KitEmptyState(title: BoardCopy.waiting, systemImage: "arrow.triangle.2.circlepath")
            case .unavailable(let reason):
                KitEmptyState(title: reason, systemImage: "exclamationmark.triangle")
            case .empty:
                KitEmptyState(
                    title: BoardCopy.emptyTitle, systemImage: "tray", description: BoardCopy.emptyDetail
                )
            case .ok(let summary, let changes, let timeline, let capabilities):
                section(
                    summary: summary, changes: changes, timeline: timeline, capabilities: capabilities)
            }
        }
        .padding(host.metric("spacing.m"))
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }

    @ViewBuilder
    private func section(
        summary: BoardSummary,
        changes: [BoardChange],
        timeline: [BoardBucket],
        capabilities: [BoardCapability]
    ) -> some View {
        switch host.viewId {
        case "changes":
            ChangesView(host: host, changes: changes)
        case "timeline":
            TimelineView(host: host, buckets: timeline)
        case "capabilities":
            CapabilitiesView(host: host, capabilities: capabilities)
        default:
            // 未知 viewId 落总览：宿主只会用清单里的四个名字。
            OverviewView(host: host, summary: summary, changes: changes)
        }
    }
}

// MARK: - 总览

private struct OverviewView: View {
    let host: PanelHost
    let summary: BoardSummary
    let changes: [BoardChange]

    private var columns: [GridItem] {
        let spacing = host.metric("spacing.s")
        return [
            GridItem(.flexible(), spacing: spacing), GridItem(.flexible(), spacing: spacing),
            GridItem(.flexible(), spacing: spacing), GridItem(.flexible(), spacing: spacing),
        ]
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: host.metric("spacing.m")) {
                LazyVGrid(columns: columns, spacing: host.metric("spacing.s")) {
                    metricCard("提案总数", summary.total)
                    metricCard("已归档", summary.archived)
                    metricCard("已完成", summary.done)
                    metricCard("进行中", summary.active)
                    metricCard("无任务", summary.noTasks)
                    metricCard("能力数", summary.capabilities)
                    metricCard("任务总数", summary.totalTasks)
                    metricCard("已勾任务", summary.doneTasks)
                }
                .padding(host.metric("spacing.s"))
                .kitSurface(.cardLarge)

                Text(BoardCopy.distTitle).kitText(.label, tone: .fgSecondary)
                DistributionBar(
                    host: host, done: summary.done, active: summary.active, noTasks: summary.noTasks)

                Text(BoardCopy.recentTitle).kitText(.label, tone: .fgSecondary)
                let recent = Array(changes.sorted { $0.created > $1.created }.prefix(8))
                if recent.isEmpty {
                    KitEmptyState(title: BoardCopy.filterEmpty, systemImage: "doc.text")
                } else {
                    VStack(spacing: host.metric("spacing.xs")) {
                        ForEach(Array(recent.enumerated()), id: \.offset) { _, item in
                            recentRow(item)
                        }
                    }
                }
            }
        }
    }

    private func metricCard(_ title: String, _ value: Int) -> some View {
        VStack(spacing: host.metric("spacing.xs")) {
            Text("\(value)").kitText(.title, tone: .fgPrimary)
            Text(title).kitText(.caption, tone: .fgTertiary)
        }
        .frame(maxWidth: .infinity)
        .padding(host.metric("spacing.s"))
        .kitSurface(.card)
    }

    private func recentRow(_ item: BoardChange) -> some View {
        HStack(spacing: host.metric("spacing.s")) {
            Text(item.name).kitText(.mono, tone: .fgPrimary).lineLimit(1)
            Spacer(minLength: 0)
            if !item.created.isEmpty {
                Text(item.created).kitText(.meta, tone: .fgTertiary)
            }
            KitTag(item.state.text, role: item.state.tagRole)
        }
        .padding(host.metric("spacing.s"))
        .kitSurface(.inset)
    }
}

/// 三段分布条：颜色全部经 Kit 角色取，绝不写死色值。
private struct DistributionBar: View {
    let host: PanelHost
    let done: Int, active: Int, noTasks: Int

    var body: some View {
        let parts: [(Int, String)] = [
            (done, KitRole.statusDoneFg.rawValue),
            (active, KitRole.statusRunningFg.rawValue),
            (noTasks, KitRole.statusMutedFg.rawValue),
        ]
        let sum = max(1, done + active + noTasks)
        GeometryReader { geo in
            HStack(spacing: 0) {
                ForEach(Array(parts.enumerated()), id: \.offset) { _, part in
                    host.panelColor(part.1)
                        .frame(width: geo.size.width * CGFloat(part.0) / CGFloat(sum))
                }
            }
        }
        .frame(height: BoardCopy.distributionHeight)
        .clipShape(RoundedRectangle(cornerRadius: host.metric("radius.s")))
    }
}


    // MARK: - 提案

    private struct ChangesView: View {
        let host: PanelHost
        let changes: [BoardChange]
        @State private var query: String = ""

        private var filtered: [BoardChange] {
            let sorted = changes.sorted { $0.created > $1.created }
            return query.isEmpty ? sorted : sorted.filter { $0.name.localizedCaseInsensitiveContains(query) }
        }

        var body: some View {
            VStack(alignment: .leading, spacing: host.metric("spacing.s")) {
                KitSearchField(text: $query, placeholder: BoardCopy.changeSearch)
                if filtered.isEmpty {
                    KitEmptyState(title: BoardCopy.filterEmpty, systemImage: "magnifyingglass")
                } else {
                    ScrollView {
                        // 最多 2000 项，LazyVStack 按需建视图，不能一次全建。
                        LazyVStack(spacing: host.metric("spacing.xs")) {
                            ForEach(Array(filtered.enumerated()), id: \.offset) { _, item in
                                changeRow(item)
                            }
                        }
                    }
                }
            }
        }

        private func changeRow(_ item: BoardChange) -> some View {
            VStack(alignment: .leading, spacing: host.metric("spacing.xs")) {
                HStack(spacing: host.metric("spacing.s")) {
                    Text(item.name).kitText(.mono, tone: .fgPrimary)
                        .lineLimit(1).truncationMode(.middle)
                    Spacer(minLength: 0)
                    KitTag(item.state.text, role: item.state.tagRole)
                }
                HStack(spacing: host.metric("spacing.s")) {
                    if !item.created.isEmpty {
                        Text(item.created).kitText(.meta, tone: .fgTertiary)
                    }
                    // 进度条按当帧 ratio 归一；total 为 0 时不冒充「完成」，标 0/0。
                    KitProgress(size: .xs, mode: .determinate(min(max(item.ratio, 0), 1)))
                    Text("\(item.done)/\(item.total)").kitText(.meta, tone: .fgSecondary)
                    Spacer(minLength: 0)
                    fileBadges(item)
                    KitTag(item.capabilityCount, role: .neutral)
                }
            }
            .padding(host.metric("spacing.s"))
            .kitSurface(.card)
        }

        /// 文件徽标只画存在的那几份：用系统 SF Symbol 的 Text 形态，按语义色着色，
        /// 不用写死颜色的圆点（那会在深浅主题下丢失可分辨性）。
        @ViewBuilder
        private func fileBadges(_ item: BoardChange) -> some View {
            if item.hasProposal {
                Text(Image(systemName: "doc.text")).kitText(.caption, tone: .fgSecondary)
                    .help(BoardCopy.proposalFile)
            }
            if item.hasDesign {
                Text(Image(systemName: "pencil.ruler")).kitText(.caption, tone: .fgSecondary)
                    .help(BoardCopy.designFile)
            }
            if item.hasTasks {
                Text(Image(systemName: "checklist")).kitText(.caption, tone: .fgSecondary)
                    .help(BoardCopy.tasksFile)
            }
            if item.hasSpecs {
                Text(Image(systemName: "folder")).kitText(.caption, tone: .fgSecondary)
                    .help(BoardCopy.specsFile)
            }
        }
    }

    // MARK: - 时间线（选原生面板的核心理由：连续标度柱状图 IR 表达不了）

    private struct TimelineView: View {
        let host: PanelHost
        let buckets: [BoardBucket]

        var body: some View {
            if buckets.isEmpty {
                KitEmptyState(title: BoardCopy.timelineEmpty, systemImage: "chart.bar")
            } else {
                chart
            }
        }

        private var chart: some View {
            // 一次测量可用高度，几百根柱子不再各建一个 GeometryReader。
            let peak = buckets.map(\.count).max() ?? 0
            let ordered = buckets.sorted { $0.date < $1.date }
            return GeometryReader { geo in
                ScrollView(.horizontal) {
                    HStack(alignment: .bottom, spacing: host.metric("spacing.s")) {
                        ForEach(Array(ordered.enumerated()), id: \.offset) { _, bucket in
                            column(bucket, peak: peak, plot: geo.size.height)
                        }
                    }
                    .padding(.horizontal, host.metric("spacing.s"))
                }
            }
            .frame(height: BoardCopy.plotHeight)
        }

        private func column(_ bucket: BoardBucket, peak: Int, plot: CGFloat) -> some View {
            // 高度按本次最大 count 归一；最矮留 2pt，避免小值柱子看不见；
            // 颜色走 Kit 的品牌角色，深浅主题下都成立。
            let available = max(0, plot - BoardCopy.plotReserve)
            let height = peak > 0 ? max(2, available * CGFloat(bucket.count) / CGFloat(peak)) : 2
            return VStack(spacing: host.metric("spacing.xs")) {
                Text("\(bucket.count)").kitText(.annotation, tone: .fgSecondary)
                Rectangle()
                    .fill(host.panelColor(KitRole.brandBase.rawValue))
                    .frame(width: BoardCopy.barWidth, height: height)
                Text(bucket.label).kitText(.annotation, tone: .fgTertiary)
            }
        }
    }

    // MARK: - 能力

    private struct CapabilitiesView: View {
        let host: PanelHost
        let capabilities: [BoardCapability]
        @State private var query: String = ""

        private var filtered: [BoardCapability] {
            let sorted = capabilities.sorted { $0.count > $1.count }
            return query.isEmpty ? sorted : sorted.filter { $0.name.localizedCaseInsensitiveContains(query) }
        }

        var body: some View {
            VStack(alignment: .leading, spacing: host.metric("spacing.s")) {
                KitSearchField(text: $query, placeholder: BoardCopy.capabilitySearch)
                if filtered.isEmpty {
                    KitEmptyState(title: BoardCopy.filterEmpty, systemImage: "magnifyingglass")
                } else {
                    ScrollView {
                        LazyVStack(spacing: host.metric("spacing.xs")) {
                            ForEach(Array(filtered.enumerated()), id: \.offset) { _, cap in
                                capabilityRow(cap)
                            }
                        }
                    }
                }
            }
        }

        private func capabilityRow(_ cap: BoardCapability) -> some View {
            let shown = Array(cap.changes.prefix(3))
            let extra = cap.changes.count - shown.count
            return VStack(alignment: .leading, spacing: host.metric("spacing.xs")) {
                HStack(spacing: host.metric("spacing.s")) {
                    Text(cap.name).kitText(.mono, tone: .fgPrimary)
                        .lineLimit(1).truncationMode(.middle)
                    Spacer(minLength: 0)
                    KitTag(cap.count, role: .info)
                }
                HStack(spacing: host.metric("spacing.xs")) {
                    ForEach(Array(shown.enumerated()), id: \.offset) { _, name in
                        Text(name).kitText(.monoSmall, tone: .fgTertiary).lineLimit(1)
                    }
                    if extra > 0 {
                        Text("+\(extra)").kitText(.annotation, tone: .fgTertiary)
                    }
                }
            }
            .padding(host.metric("spacing.s"))
            .kitSurface(.card)
        }
    }
    