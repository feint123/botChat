# OpenSpec 提案看板（`botchat.openspec-board`）

    把当前项目 `openspec/` 下的提案（change）以**图形化原生面板**呈现。

    打开后是一个面板列，内含**四个宿主原生页签**（由 `client.view.group` 合成，不是插件自绘）：

    | 页签 | viewId | 内容 |
    |---|---|---|
    | 总览 | `overview` | 统计卡片（提案数 / 归档 / 完成 / 进行中 / 无任务 / 能力数 / 任务总数 / 已勾任务）、状态分布条、最近提案 |
    | 提案 | `changes` | 全部提案清单：名称、日期、任务进度条、状态标签、文件徽标、能力数；支持按名称过滤 |
    | 时间线 | `timeline` | 按创建日期的柱状图，高度按当帧最大 count 归一 |
    | 能力 | `capabilities` | capability 引用分布：名称、引用次数、被哪些提案引用 |

    列头标题与刷新按钮由宿主 chrome 提供，面板内容区**不再重复**这两样。

    ## 为什么是原生面板而不是 IR

    IR 的 17 个节点能表达文字、列表、按钮、进度，但**表达不了柱状图**：时间线需要按 count
    归一高度自绘，IR 里没有矩形、没有坐标，且明令禁止 `width` / `height` / `padding` 这类键。
    选原生面板的判据就是这一个。

    ## 目录

    | 文件 | 作用 |
    |---|---|
    | `manifest.json` | 清单 v2：四条 `client.view`（同 `group` 合成一列页签）+ QuickBar 命令 + `fs.read` 权限 |
    | `plugin.py` | 服务端数据层：扫 `openspec/`，产 `botchat.panel/1` 的 data；按视图裁剪读取 |
    | `Panels/Board.swift` | 客户端界面：一份源码，按 `host.viewId` 分四段渲染 |
    | `CONTRACT.md` | 两侧共享的**数据契约**（字段、`state` 判据、预算、页签归属、客户端纪律） |

    ## 权限

    只请求一项：

    ```json
    "permissions": { "fs.read": ["${workspace}/openspec"] }
    ```

    `${workspace}` 在**清单侧**按当前会话的工作目录展开；插件代码里传的是
    `state.workingDir + "/openspec/..."` 的绝对路径（`ctx.host.fs.read` 的实参不做占位符替换，
    带 `${workspace}` 会被判越界）。两侧口径不同是契约现状，细节见 `CONTRACT.md` §1。

    **零写入**：本插件不申请 `fs.write`，不改任何文件。

    ## 性能（实测，见 `CONTRACT.md` §7）

    `fs.read` 每次调用都要现读一次授权（约 3.5ms），故按视图裁剪读取面：

    | 视图 | 读取次数 | 实测耗时 |
    |---|---|---|
    | `overview` | 429（只 tasks） | 1.44s |
    | `changes` | 429（只 tasks） | 1.29s |
    | `timeline` | 305（只 yaml） | 0.15s |
    | `capabilities` | 0 | 0.06s |

    渲染预算是 2s。代价：`overview` / `changes` 的 `created` 为空串（日期只有时间线页需要）。

    ## 安装

    插件目录不在仓库里，运行时落在可写根：

    ```
    ~/Library/Application Support/botChat/server/Extensions/botchat.openspec-board/
    ```

    三条路任选：

    1. 设置页安装：`POST /api/extensions/install`，body `{"source_path": "<本包绝对路径>"}`；
    2. 手工复制：把整个目录拷到上面那个路径（目录名 MUST 等于清单 `id`）；
    3. 随 app 分发：放 `clientSide/botChat/Extensions/<id>/`，构建时进 bundle。

    装好后：

    1. 设置里**启用**；
    2. 授权 `fs.read`（前缀 `${workspace}/openspec`）；
    3. `POST /api/extensions/host/restart`（本期无热重载，改包必须重启宿主）；
    4. 打开面板列的「OpenSpec 提案」，四个页签在同一列内切换。

    ## 对账与自检

    ```bash
    # 清单 + 包形态 + Swift 源码门禁预检（需 Python 3.11）
    serverSide/.venv/bin/python \
      ~/.agents/skills/botchat-plugin-authoring/scripts/check_plugin.py \
      serverSide/examples/extensions/botchat.openspec-board

    # 面板离线编译（不需要起宿主）
    python3 scripts/build-panel.py \
      --package serverSide/examples/extensions/botchat.openspec-board \
      --view overview --source Panels/Board.swift --out /tmp/openspec-board-panel
    ```

    > `check_plugin.py` 会把 `import BotChatKit` 报成「不在白名单」，那是**该脚本白名单陈旧**
    > （权威门禁 `PanelSourceGate.swift` 明确允许 BotChatKit）。doctor 部分（清单与包形态）
    > 才是它的有效结论：本包 0 硬伤 / 0 告警。
    