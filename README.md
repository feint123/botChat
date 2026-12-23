# botChat

群聊式 Agent 任务编排桌面应用（macOS 原生客户端 + 内置服务端）。

你只说要什么，主 Agent 拆解需求并现场合成子 Agent 并行执行；过程、权限审批与结果都落回同一条时间线，可见、可追问、可回放。

- 官网与下载：<https://feint123.github.io/botChat/>
- 插件开发文档：<https://feint123.github.io/botChat/plugins.html>
- 最新版本与安装包：<https://github.com/feint123/botChat/releases/latest>
- 更新日志：<https://feint123.github.io/botChat/#changelog>

## 核心能力

| 方向 | 说明 |
| --- | --- |
| 群聊式编排 | 主 Agent 按需合成子 Agent 并行执行，子结果自动投递、汇聚；父会话不阻塞等待；子 Agent 以 @名字 发言，活动胶囊显示实时动作 |
| 流程编排与外部触发 | 一句话生成可编辑 DAG，节点超时 / 退避重试 / 重启恢复；需拍板的节点停在 Decision Gate（桌面与手机都能批）；模板 / 定时 / GitHub、Linear、通用 Webhook（验签 + 幂等）均可触发 |
| 过程可见 | 主/子 Agent 消息、活动胶囊与终态气泡同屏（聊天模式把工具过程收进后台与轨迹面板）；故障给人话标题，机读细节折叠 |
| 决策卡与提问卡 | 需要拍板的问题在卡片上直接作答，答复作为独立段落注入执行 prompt；审批与授权也走卡片 |
| 多列工作区 | 对话流恒为主列，文件预览 / 变更 / 子会话 / 待办 / 浏览器 / 插件面板按需开成副列；可拖拽调宽、最大化；引用是正文里的 Markdown 行锚链接 |
| 权限与沙盒 | 会话级权限三档（手动确认 / 智能托管 / 完全自动），命令执行接入 Seatbelt 内核沙盒，系统安全黑名单恒硬拦截；已记住权限可撤销 |
| 记忆与工作树 | 记忆真相源为磁盘 Markdown（`user` / `memory` / `orchestration` 三级 scope），近期变更可撤销；长对话自动压缩；每轮变更可撤销 / 重新应用；工作树改动可审查、另存分支或合并 |
| 插件体系（Agent Bundle v3） | 一个目录 = 一个插件，承载技能、MCP 连接、子助手、规则与生命周期钩子；扩展中心内置 15 个精选插件，支持精选商店 / Git 仓库 / 本地文件夹安装 |
| MCP Apps | 支持标准 MCP Apps（SEP-1865），工具声明的 `ui://` 界面在副面板或对话流内联卡片打开，跟随主题与尺寸，工具调用与结果实时同步 |
| 模型与路由 | 多模型提供方（OAuth / API Key / 本机 Ollama）、自定义模型、Auto 路由与思考深度联动；定时任务、预算与用量统计；ACP 外部助手（Claude Code / Codex / Gemini CLI / OpenCode 等） |

## 安装与更新

- 要求 macOS 26.1 及以上、Apple Silicon（arm64）。
- 从[最新 Release](https://github.com/feint123/botChat/releases/latest)下载 `botChat-<版本>.dmg` 安装；安装后由应用内 [Sparkle](https://sparkle-project.org/) 自动更新，无需再次手动下载。
- 首次打开若被 macOS 拦下：在「访达 → 应用程序」右键点「打开」并确认；或执行 `sudo xattr -dr com.apple.quarantine /Applications/botChat.app`（详情见[安装说明](https://feint123.github.io/botChat/#install)）。

## 插件开发

插件采用极简 **Agent Bundle（v3）** 格式，无需私有 SDK 或编译，落盘即可热加载：

```text
~/.botchat/plugins/<slug>/
├── plugin.json               # 必需：name / displayName / description / category / suggestedPrompts
├── skills/<skill>/SKILL.md   # 可选：工作流 SOP，自动进入 / 斜杠菜单
├── mcp.json                  # 可选：标准 mcpServers 连接与授权提示
├── agents/<role>.md          # 可选：可委派的专家子助手
├── rules/AGENTS.md           # 可选：启用期间自动注入的规则
└── hooks.json                # 可选：轮次结束钩子（默认未批准，需在详情页开启）
```

- 项目级插件可放在 `<repo>/.agents/plugins/`；同时兼容 Codex / Claude / Antigravity 插件仓库清单格式。
- 交互界面通过 MCP Apps（SEP-1865）的 `_meta.ui.resourceUri` 声明，不影响模型上下文工具预算。
- 在应用内敲 `/create-plugin` 可按规范生成插件目录；完整开发手册见 <https://feint123.github.io/botChat/plugins.html>。

## 本仓库的内容

`main` 分支承载项目官网（GitHub Pages）与自动更新订阅：

| 路径 | 说明 |
| --- | --- |
| `index.html` | 落地页单文件构建产物（由 `web/` 生成，勿直接编辑） |
| `plugins.html` | 插件开发文档单文件构建产物（由 `web/src/plugins/` 生成） |
| `appcast.xml` | Sparkle 自动更新 feed（EdDSA 签名，保留最近 10 个版本） |
| `notes/` | 各版本 release notes HTML（appcast 外链与更新日志数据来源） |
| `web/` | 站点 Vue 3 + Vite 源码，构建时内联为自包含单文件页面 |

两条发布通道：

- `updates` Release：存放全部历史版本的 `botChat-<版本>.zip`，appcast 的下载链接恒定指向这里，客户端自动更新只从这条通道取，只保留最近 10 个版本。
- `v<版本>` Release（Latest）：只放当前版本的 `botChat-<版本>.dmg`，落地页「下载 macOS 版」指向这里；旧版本在发版时删除。

## 本地预览站点

```bash
cd web
npm install
npm run build        # 分别产出 dist/index/index.html 与 dist/plugins/plugins.html
npm run publish:dry # 校验单文件自包含与双页互链（不写盘）
```

`npm run publish` 会在校验通过后原子替换仓库根的 `index.html` 与 `plugins.html`。

## 更新日志

各版本说明见 [`notes/`](notes/) 与[官网更新日志](https://feint123.github.io/botChat/#changelog)；安装包与历史版本见 [Releases](https://github.com/feint123/botChat/releases)。
