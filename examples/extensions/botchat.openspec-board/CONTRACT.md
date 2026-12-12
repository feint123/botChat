# OpenSpec 提案看板 — 内部契约

    本文件是 `botchat.openspec-board` 两个实现面（服务端 `plugin.py` 产数据 / 包内 `Panels/Board.swift` 画界面）
    的**唯一共享契约**。任何一侧改动字段都必须先改这里。

    ## 1. 数据来源与限制

    数据全部来自当前会话工作目录下的 `openspec/`：

    ```
    <workingDir>/openspec/changes/<change>/{proposal.md,design.md,tasks.md,specs/,...}
    <workingDir>/openspec/changes/<change>/.openspec.yaml      # created: YYYY-MM-DD
    <workingDir>/openspec/specs/                                # 可能不存在
    <workingDir>/openspec/archive/<change>/                     # 已归档
    ```

    三条已实测的硬约束（决定了实现形态，**MUST NOT 改动**）：

    1. **目录只有一个来源**：插件侧 `ctx.host.fs.read` 的实参**不做** `${workspace}` 替换，只做 `expanduser`；
       带占位符的实参会被判越界。唯一能拼出真实绝对路径的事实是 `payload["state"]["workingDir"]`。
       取不到 `workingDir` ⇒ 直接返回 `unavailable`，**MUST NOT 用进程 cwd 顶替**。
    2. **清单侧前缀只能用 `${workspace}`**：`${workspace}` 在**清单侧**按当前会话 `workingDir` 展开
       （`host_manager._scope_anchor_of`）。故 `manifest.json` 写 `fs.read: ["${workspace}/openspec"]`，
       而插件代码里传的是 `workingDir + "/openspec/..."` 的**绝对路径**。两侧口径不同是契约现状，不是笔误。
    3. **渲染期禁写**：`ui.render` 期间 `fs.write` 被直接拒；本插件只读，故不存在该问题。
       目录枚举用 `os.scandir`（实测审计钩子只拦 `open` 读内容，不拦 `scandir`）；
       文件**内容**读取一律走 `ctx.host.fs.read`，不走内置 `open`（会被沙箱拒）。

    ## 2. 预算

    | 项 | 值 | 后果 |
    |---|---|---|
    | 渲染预算 | 2s | 超时即该帧降级 |
    | 面板 data | ≤256 KB，深度 ≤8，单数组 ≤2000 | 超限只降级该 slot |
    | 键名 | `[A-Za-z_][A-Za-z0-9_]*`，MUST NOT 以 `_` 开头 | 非法即整份降级 |

    实测（432 个 change）：`scandir` 0.4ms，全量解析（含逐份 `tasks.md` 计数）264ms，JSON 约 100 KB。
    故**全量一次算出、进程内缓存**，不做分页往返；筛选与排序全在客户端本地完成。

    ## 3. 载荷形状（`botchat.panel/1` 的 `data`）

    顶层必为对象。`status` 恒存在，取值封闭三档：`ok` / `empty` / `unavailable`。

    ### 3.1 `status = "ok"`

    ```jsonc
    {
      "status": "ok",
      "root": "/abs/path/to/openspec",     // 展示用；已做 ~ 折叠
      "generatedAt": "2026-12-08T07:12:33Z",
      "summary": {
        "total": 432,          // changes 目录下条目数
        "archived": 12,        // archive 下条目数
        "done": 162,           // tasks 全勾完的提案数
        "active": 266,         // 有任务未勾完
        "noTasks": 4,          // 没有 tasks.md 或零任务
        "capabilities": 531,   // 全部提案引用的 capability 数（去重）
        "totalTasks": 9000,
        "doneTasks": 7000
      },
      "changes": [ /* Change[]，见 3.2，按 created 倒序，最多 2000 项 */ ],
      "timeline": [ /* Bucket[]，见 3.3，按日期升序，最多 400 项 */ ],
      "capabilities": [ /* Capability[]，见 3.4，按引用数倒序，最多 300 项 */ ]
    }
    ```

    ### 3.2 `Change`

    ```jsonc
    {
      "name": "add-a2ui-data-binding",   // 目录名，恒非空
      "created": "2026-10-17",           // .openspec.yaml 的 created；缺失时为空串（MUST NOT 编造）
      "done": 59,                        // tasks.md 里 [x] 的条数
      "total": 60,                       // tasks.md 里 [x]/[ ] 合计
      "ratio": 0.98,                     // done/total；total==0 时为 0.0（MUST NOT 用 1.0 冒充完成）
      "state": "done",                   // 封闭四档：done / partial / empty / none
      "capabilityCount": 5,
      "has": {                           // 该提案有哪些文件；面板据此画小徽标
        "proposal": true, "design": true, "tasks": true, "specs": true
      },
      "capabilities": ["a2ui-catalog", "a2ui-data-model"],  // 最多 12 项
      "archived": false
    }
    ```

    `state` 判据（**逐条对应面板的取色与文案，MUST NOT 另立口径**）：
    - `total == 0` 且无 `tasks.md` ⇒ `"none"`
    - `total == 0` 但有 `tasks.md` ⇒ `"empty"`
    - `done == total` ⇒ `"done"`
    - 其余 ⇒ `"partial"`

    ### 3.3 `Bucket`（timeline）

    ```jsonc
    { "date": "2026-10-17", "label": "10-17", "count": 8, "done": 5 }
    ```

    按 `created` 聚合；`created` 为空的提案**不进 timeline**（面板在 summary 里另有交代）。

    ### 3.4 `Capability`

    ```jsonc
    { "name": "a2ui-catalog", "count": 3, "changes": ["add-a2ui-data-binding", "adopt-a2ui-surfaces"] }
    ```

    `changes` 最多 12 项，`count` 是**真实**引用数（可大于 `changes` 长度）。

    ### 3.5 `status = "empty"`

    `openspec/changes` 存在但没有任何子目录：

    ```jsonc
    { "status": "empty", "root": "...", "generatedAt": "..." }
    ```

    ### 3.6 `status = "unavailable"`

    ```jsonc
    { "status": "unavailable", "root": "", "reason": "中文原因，面板原样显示、不重算" }
    ```

    `reason` 的取值（面板只需原样显示）：`缺 state.workingDir`、`openspec 目录不存在`、
    `读取 openspec 失败：<原因>`。

    ## 4. 动作

    只有一个动作 `refresh`（面板 header 的 `client.view.actions[].host = "refresh"`，
    以及面板内 `host.dispatch("refresh", [:])`）。插件收到后清缓存并重算，返回整份新 data。

    面板侧点了刷新**必须能看见变化**：`generatedAt` 每次都变，故即便文件没动，视图也会重绘。

    ## 5. 客户端实现纪律（Swift 侧）

    - 入口 MUST 用 `@_cdecl("botchat_panel_entry")` 导出；**MUST NOT** 写 `@objc(BotChatPanelEntry)`
      —— 该形态已被 `PanelSourceGate` 判为阻塞级错误（固定类名会让同进程第二个面板拿不到自己的类）。
    - 用了任何 Kit 组件就必须在根挂 `.panelKitRoot(host)`，否则静默退回系统色。
    - 间距只能走 `host.metric(...)`，可用键**只有** `spacing.xs`(4) / `spacing.s`(6) / `spacing.m`(10) / `spacing.l`(14)
      / `radius.s` / `radius.m` / `radius.l` / `row.height` / `fontScale`；未知键回落 8pt 并打日志。
    - 字号只能走 `.kitText(_:tone:)`（`KitTextStyle`：`body` `caption` `label` `control` `title`
      `sectionTitle` `mono` `monoSmall` `meta` `annotation` `annotationSmall`）。
    - 颜色只能走 `KitRole`（或 `host.panelColor(role.rawValue)`）；**禁**写死 RGB / 十六进制。
    - 对 `KitRole` / `KitMetric` / `KitTextStyle` 写 `switch` 时 MUST 以 `@unknown default` 收尾（否则告警）。
    - 禁 `FileManager` / `URLSession` / `Process(` / `NSTask` / `NSWindow(` / `NSPanel(` / `dlopen` / `dlsym` 等。
    - `update(data:)` 只换 `hosting.rootView`，**MUST NOT** 重建 `NSHostingView`（会丢滚动与展开态）。

## 6. 页签与列头归属（2026-12-08 修正）

清单里四条 `client.view` 带同一个 `group: "openspec"`，宿主把它们合成**一列带原生页签**
（`docs/extension-panel-native.md` 第 14.1 节）。由此派生的三条硬约束：

1. **面板 MUST NOT 画标题**：列头由宿主 chrome 画（`client.view.title`），
   面板再画一次就是双层 header（`ExtensionPanelColumn+Chrome.swift`「一条列只有一条
   宿主 chrome 行」）。
2. **面板 MUST NOT 画刷新按钮**：`client.view.actions` 里的 `refresh` 已由宿主画在列头
   操作簇里；面板内再画一个是第二个入口，用户会看到两个刷新。
3. **面板 MUST NOT 自绘页签**：四个页签各是一个独立实例、各自一次渲染，
   面板拿到的 `host.viewId` 就是「我是哪一页」，按它选段即可。

四段与 viewId 的对应：`overview` / `changes` / `timeline` / `capabilities`。

## 7. 渲染预算与按视图裁剪读取（2026-12-08 实测）

`fs.read` 每次调用都有固定成本：宿主 `host_dispatch._policy` **每次现读一次授权**
（`StatePermissionsResolver` 刻意不缓存，约 3.5ms/次）。实测：

| 读取范围 | 次数 | 耗时 | 2s 预算 |
|---|---|---|---|
| tasks + yaml（全量） | 734 | 2.49~3.03s | **超** |
| 只 tasks | 429 | 1.31~1.52s | 通过 |

故每个视图只读它真正要显示的那一类（`need_tasks` / `need_created`）：

| 视图 | 读 tasks | 读 yaml | 次数 | 实测 |
|---|---|---|---|---|
| `overview` | 是 | 否 | 429 | 1.44s |
| `changes` | 是 | 否 | 429 | 1.29s |
| `timeline` | 否 | 是 | 305 | 0.15s |
| `capabilities` | 否 | 否 | 0 | 0.06s |

代价必须知道：`overview` / `changes` 的 `created` 字段是空串（面板显示为空、排序退回按
名字），因为日期只有时间线页需要。**MUST NOT 用目录 mtime 顶替 `created`**：本仓 checkout
后所有目录 mtime 都是同一天（实测 433 个提案只有 2 个不同日期），时间线会被挤成一根柱子。

## 8. 空 data 是「等待」，不是「读不懂」

宿主首次 `update` 之前推的是 `PanelData([:])`，此时 `status` 是**空串**。面板 MUST 把它
判成 `.waiting`（显示「正在读取…」），MUST NOT 落进「数据状态无法识别」的兜底分支 ——
那会把「还没拿到数据」误报成「数据坏了」（这是 v0.1.0 的真实故障）。
