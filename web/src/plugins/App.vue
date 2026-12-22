<template>
  <div class="pp-top">
    <div class="pp-top-in">
      <a class="pp-back" href="./index.html">← botChat</a>
      <span class="pp-brand">插件开发文档</span>
      <span class="pp-tag">Agent Bundle v3</span>
      <span class="sp"><a href="https://github.com/feint123/botChat">GitHub ↗</a></span>
    </div>
  </div>

  <div class="pp-layout">
    <aside class="pp-toc">
      <p class="pp-toc-t">目录</p>
      <nav aria-label="章节目录">
        <a v-for="s in sections" :key="s.id" :href="'#' + s.id">
          <span class="n">{{ s.n }}</span><span>{{ s.title }}</span>
        </a>
      </nav>
    </aside>

    <main class="pp-main">
      <header class="pp-hero">
        <p class="pp-kicker">BOTCHAT · AGENT BUNDLE</p>
        <h1>写一个 botChat 插件</h1>
        <p class="lead">一个目录、一份 <code>plugin.json</code>，能力文件按需放入 —— 就是插件。
          无需私有 SDK 或编译步骤，写好落盘即可热加载；同一目录格式兼容 botChat、Codex、Antigravity 与 Claude 插件仓库。</p>
        <div class="pp-chips">
          <span class="pp-chip"><b>清单</b> plugin.json</span>
          <span class="pp-chip"><b>能力</b> 技能 · MCP · 子助手 · 规则 · 钩子</span>
          <span class="pp-chip"><b>界面</b> MCP Apps（SEP-1865）</span>
          <span class="pp-chip"><b>安装</b> 精选商店 / Git / 本地</span>
          <span class="pp-chip"><b>兼容</b> 4 生态清单</span>
          <span class="pp-chip"><b>钩子</b> 显式批准后运行</span>
        </div>
      </header>

      <section v-for="s in sections" :id="s.id" :key="s.id" class="pp-sec">
        <p class="pp-kicker">{{ s.n }} / {{ s.kicker }}</p>
        <h2>{{ s.n }} {{ s.title }}</h2>

        <template v-for="(b, bi) in s.blocks" :key="bi">
          <p v-if="b.k === 'p'" class="md">
            <span v-for="(x, xi) in b.v" :key="xi"><code v-if="x.code">{{ x.code }}</code><b v-else-if="x.strong">{{ x.text }}</b><template v-else>{{ x.text }}</template></span>
          </p>

          <ul v-else-if="b.k === 'ul'" class="pp-list">
            <li v-for="(item, li) in b.v" :key="li">
              <span v-for="(x, xi) in item" :key="xi"><code v-if="x.code">{{ x.code }}</code><b v-else-if="x.strong">{{ x.text }}</b><template v-else>{{ x.text }}</template></span>
            </li>
          </ul>

          <pre v-else-if="b.k === 'code'" class="pp-code" :data-lang="b.lang"><code>{{ b.v }}</code></pre>

          <div v-else-if="b.k === 'note'" class="pp-note" :class="{ warn: b.tone === 'warn' }">
            <span class="t">{{ b.title }}</span>
            <p v-for="(item, ni) in b.v" :key="ni">
              <span v-for="(x, xi) in item" :key="xi"><code v-if="x.code">{{ x.code }}</code><b v-else-if="x.strong">{{ x.text }}</b><template v-else>{{ x.text }}</template></span>
            </p>
          </div>

          <h3 v-else-if="b.k === 'h3'">
            <span v-for="(x, xi) in b.v" :key="xi"><code v-if="x.code">{{ x.code }}</code><b v-else-if="x.strong">{{ x.text }}</b><template v-else>{{ x.text }}</template></span>
          </h3>

          <div v-else-if="b.k === 'chips'" class="pp-chips">
            <span v-for="(ch, ci) in b.v" :key="ci" class="pp-chip"><b>{{ ch.t }}</b> {{ ch.d }}</span>
          </div>

          <div v-else-if="b.k === 'tbl'" class="pp-tbl-wrap">
          <table class="pp-tbl">
            <thead>
              <tr><th v-for="(h, hi) in b.head" :key="hi">{{ h }}</th></tr>
            </thead>
            <tbody>
              <tr v-for="(row, ri) in b.rows" :key="ri">
                <td v-for="(cell, ci) in row" :key="ci" :data-th="b.head[ci]">
                  <span v-for="(x, xi) in cell" :key="xi"><code v-if="x.code">{{ x.code }}</code><b v-else-if="x.strong">{{ x.text }}</b><template v-else>{{ x.text }}</template></span>
                </td>
              </tr>
            </tbody>
          </table>
          </div>

          <div v-else-if="b.k === 'step'" class="pp-step">
            <div class="h"><span class="n">{{ b.n }}</span><span class="w">{{ b.w }}</span></div>
            <template v-for="(sb, si) in b.blocks" :key="si">
              <p v-if="sb.k === 'p'">
                <span v-for="(x, xi) in sb.v" :key="xi"><code v-if="x.code">{{ x.code }}</code><b v-else-if="x.strong">{{ x.text }}</b><template v-else>{{ x.text }}</template></span>
              </p>
              <pre v-else-if="sb.k === 'code'" class="pp-code" :data-lang="sb.lang"><code>{{ sb.v }}</code></pre>
              <div v-else-if="sb.k === 'tbl'" class="pp-tbl-wrap">
              <table class="pp-tbl">
                <thead><tr><th v-for="(h, hi) in sb.head" :key="hi">{{ h }}</th></tr></thead>
                <tbody>
                  <tr v-for="(row, ri) in sb.rows" :key="ri">
                    <td v-for="(cell, ci) in row" :key="ci" :data-th="sb.head[ci]">
                      <span v-for="(x, xi) in cell" :key="xi"><code v-if="x.code">{{ x.code }}</code><b v-else-if="x.strong">{{ x.text }}</b><template v-else>{{ x.text }}</template></span>
                    </td>
                  </tr>
                </tbody>
              </table>
              </div>
              <h3 v-else-if="sb.k === 'h3'">
                <span v-for="(x, xi) in sb.v" :key="xi"><code v-if="x.code">{{ x.code }}</code><b v-else-if="x.strong">{{ x.text }}</b><template v-else>{{ x.text }}</template></span>
              </h3>
              <div v-else-if="sb.k === 'note'" class="pp-note" :class="{ warn: sb.tone === 'warn' }">
                <span class="t">{{ sb.title }}</span>
                <p v-for="(item, ni) in sb.v" :key="ni">
                  <span v-for="(x, xi) in item" :key="xi"><code v-if="x.code">{{ x.code }}</code><b v-else-if="x.strong">{{ x.text }}</b><template v-else>{{ x.text }}</template></span>
                </p>
              </div>
              <ul v-else-if="sb.k === 'ul'" class="pp-list">
                <li v-for="(item, li) in sb.v" :key="li">
                  <span v-for="(x, xi) in item" :key="xi"><code v-if="x.code">{{ x.code }}</code><b v-else-if="x.strong">{{ x.text }}</b><template v-else>{{ x.text }}</template></span>
                </li>
              </ul>
            </template>
          </div>
        </template>
      </section>
    </main>
  </div>

  <footer class="pp-foot">
    <div class="in">
      <a href="./index.html">← 回到 botChat 主页</a>
      <span>实现依据：<code>serverSide/app/plugins/</code> · <code>serverSide/builtin-skills/create-plugin/SKILL.md</code> · <code>serverSide/app/mcp/apps.py</code></span>
      <span class="r">2025–2026 · macOS 26+ · arm64</span>
    </div>
  </footer>
</template>

<script setup>
// ── 极小的行内标记解析：反引号 ⇒ <code>，**双星** ⇒ 加粗。
// 只为了让正文数据可读，不引入 v-html 与任何依赖。
function md (raw) {
  const out = []
  const re = /`([^`]+)`|\*\*([^*]+)\*\*/g
  let last = 0
  let m
  while ((m = re.exec(raw)) !== null) {
    if (m.index > last) out.push({ text: raw.slice(last, m.index) })
    if (m[1] != null) out.push({ code: m[1] })
    else out.push({ text: m[2], strong: true })
    last = m.index + m[0].length
  }
  if (last < raw.length) out.push({ text: raw.slice(last) })
  return out
}

const p = (s) => ({ k: 'p', v: md(s) })
const ul = (...items) => ({ k: 'ul', v: items.map(md) })
const code = (lang, lines) => ({ k: 'code', lang, v: lines.join('\n') })
const note = (title, ...items) => ({ k: 'note', title, v: items.map(md) })
const warn = (title, ...items) => ({ k: 'note', tone: 'warn', title, v: items.map(md) })
const chips = (...items) => ({ k: 'chips', v: items.map(([t, d]) => ({ t, d })) })
const tbl = (head, rows) => ({ k: 'tbl', head, rows: rows.map((r) => r.map(md)) })
const h3 = (title) => ({ k: 'h3', title, v: md(title) })
const step = (n, w, ...blocks) => ({ k: 'step', n, w, blocks })

const sections = [
  {
    n: '01',
    id: 'what',
    kicker: '什么是插件',
    title: '插件是什么',
    blocks: [
      p('一个插件就是**一个目录**：目录里有一份 `plugin.json` 声明「我是谁、给我什么上下文」，其余能力全部按约定目录放入 —— 没有私有 SDK、没有 `register(ctx)` 入口、没有编译步骤。写好落盘，botChat 扫描即可热加载。'),
      p('botChat 使用极简 **Agent Bundle（v3）** 格式，同时兼容 Codex / Antigravity / Claude 生态的插件仓库：清单可放在 `plugin.json`、`.codex-plugin/plugin.json` 或 `.claude-plugin/plugin.json`，MCP 配置可放在 `mcp.json`、`mcp_config.json` 或 `.mcp.json`。'),
      chips(
        ['skills/', '把工作流 SOP 自动挂进 / 斜杠菜单'],
        ['mcp.json', '标准 MCP 服务器，宿主代管凭据与连接'],
        ['agents/', '可被委派的专家子助手角色'],
        ['rules/', '启用期间自动注入的附加规则'],
        ['hooks.json', '轮次结束后的声明式钩子脚本'],
        ['MCP Apps', '工具返回的交互界面（SEP-1865）']
      ),
      p('与旧版 Extensions 的区别：**旧扩展格式（`manifest.json` + `register(ctx)` + Python 面板 + 包内 SwiftUI）已在 1.1.56 下线**，不再被扫描。插件现在只承载分类、技能、MCP 连接、子助手与规则，交互界面统一走标准 **MCP Apps**。'),
      warn('这些是明确不做的',
        '插件不能自带可执行二进制、`.app` 或越出插件目录的符号链接；安装器会拒绝逃逸链接。',
        '插件不再提供旧版 `client.view` 槽位、`server.tool.entry`、`server.hook` 等字段；写了也不会生效。',
        '本轮插件体系不提供依赖声明 / 版本互相约束；重复 `name` 按发现优先级覆盖。')
    ]
  },
  {
    n: '02',
    id: 'first',
    kicker: '第一个插件',
    title: '第一个插件：五步跑通',
    blocks: [
      p('顺序很短：**建目录 → 写清单 → 按需加能力 → 在扩展中心确认就绪 → 实际用一次**。也可以直接敲 `/create-plugin` 让 Agent 代写。'),
      step('1', '建目录：选一个发现根',
        p('个人全局插件放 `~/.botchat/plugins/<slug>/`（推荐）；仅当前仓库使用放 `<repo>/.agents/plugins/<slug>/`；也扫描兼容目录 `~/.agents/plugins/<slug>/`。`<slug>` 只用小写字母、数字、点、下划线或连字符。'),
        code('bash', [
          'mkdir -p ~/.botchat/plugins/weekly-report'
        ])
      ),
      step('2', '写 plugin.json：展示名、分类与开场白',
        p('最少只填 `name`；建议同时写 `displayName`、`description`、`version`、`category` 与至多 3 条 `suggestedPrompts`，扩展中心会据此展示卡片、分类与「立刻试试」入口。JSON 支持注释（JSONC）与尾逗号。'),
        code('json', [
          '{',
          '  "name": "weekly-report",',
          '  "displayName": "周报助手",',
          '  "description": "汇总本周 Git 提交与已完成任务，一键生成结构化中文周报。",',
          '  "version": "1.0.0",',
          '  "category": "productivity",',
          '  "suggestedPrompts": [',
          '    "根据本周 Git 提交整理一份中文研发周报",',
          '    "把今天的会议记录提炼为下周行动项",',
          '    "对比本周与上周的重点任务完成情况"',
          '  ]',
          '}'
        ])
      ),
      step('3', '按需加能力：每个目录/文件只做一件事',
        code('text', [
          '~/.botchat/plugins/weekly-report/',
          '├── plugin.json              # 必需：展示名、简介、分类、开场白',
          '├── skills/<skill>/SKILL.md  # 可选：工作流 SOP，自动进入 / 斜杠菜单',
          '├── mcp.json                 # 可选：标准 MCP 服务器（mcpServers 格式）',
          '├── agents/<role>.md         # 可选：专家子助手角色',
          '├── rules/AGENTS.md          # 可选：启用期间自动注入的系统规则',
          '└── hooks.json               # 可选：声明式钩子（默认未批准）'
        ])
      ),
      step('4', '在扩展中心确认就绪',
        p('打开设置 → 扩展中心：插件按已安装与「精选插件商店」展示，可搜索、启用/停用、查看详情。也可用「从 Git 仓库安装插件…」或「从本地文件夹安装插件…」安装到 `~/.botchat/plugins/`。'),
        p('插件详情页会列出它贡献的能力（技能 / 连接 / 子助手）与数量；缺失的凭据或 OAuth 授权会以状态标签提示（待填凭据、待授权、授权失效、已就绪等），可在此填写凭据、连接账号或重启连接。')
      ),
      step('5', '实际用一次',
        p('技能进入输入框 `/` 菜单；规则在插件启用期间自动注入；`mcp.json` 的服务器在启用后同步为托管 MCP 连接（工具自动进入模型工具目录）；`agents/*.md` 成为可委派的子助手；工具交互界面（MCP Apps）可在副面板打开。'),
        p('如果带了 `hooks.json`，记得在插件详情页手动打开「允许运行生命周期钩子」开关 —— 默认只扫描、不执行。')
      )
    ]
  },
  {
    n: '03',
    id: 'manifest',
    kicker: '清单与目录',
    title: 'plugin.json 字段与多生态兼容',
    blocks: [
      p('botChat 按固定优先级探测清单：`plugin.json` → `.codex-plugin/plugin.json` → `.claude-plugin/plugin.json`。目录名应与 `name` 一致（小写 slug），`displayName` 留空时回退为 `name`。'),
      tbl(['字段', '类型', '说明'], [
        ['`name`', 'string（必需）', '插件唯一标识，小写字母/数字/点/下划线/连字符；同一插件目录名建议与其一致'],
        ['`displayName`', 'string', '界面展示名；缺省回退 `name`'],
        ['`description`', 'string', '一句话简介，用于商店卡片与搜索结果'],
        ['`version`', 'string', '缺省 `0.1.0`'],
        ['`category`', 'string', '缺省 `general`；商店分类含 `developer`、`productivity`、`design`、`search`、`data`、`creative`'],
        ['`suggestedPrompts`', 'string[]', '至多 3 条开场白，用于卡片上的「立刻试试」'],
        ['`author` / `homepage` / `repository` / `logo`', 'string', '可选元信息'],
        ['`disabled`', 'bool', '清单级禁用标记；扩展中心的启用状态覆盖层优先']
      ]),
      p('MCP 配置与钩子同样支持 JSONC 注释与尾逗号；解析失败不会阻断扫描，只是对应能力缺失。清单与代码都不需要注册入口。'),
      note('旧版清单不兼容',
        '`manifest.json`（v2）里的 `server.tool.entry`、`server.ui.entry`、`server.hook`、`client.view`、`client.panel`、`client.theme` 等字段已随旧 Extensions 下线；把能力改写成下面的目录约定即可。')
    ]
  },
  {
    n: '04',
    id: 'capabilities',
    kicker: '能力目录约定',
    title: '六类能力：放对目录就生效',
    blocks: [
      tbl(['能力', '路径/文件', '生效方式'], [
        ['技能', '`skills/<skill>/SKILL.md`', '含 frontmatter（`name`、`description`）的技能被发现，自动进入 `/` 斜杠菜单，由模型按描述选用'],
        ['MCP 连接', '`mcp.json`（或 `mcp_config.json` / `.mcp.json`）', '启用插件时同步为插件托管的 MCP 服务器；连接与授权在插件详情页管理'],
        ['子助手', '`agents/<role>.md`', '`agents/` 下的 Markdown 成为可委派的专家子助手角色（`README`、`index` 等忽略）'],
        ['规则', '`rules/AGENTS.md`（或 `rules/*.md`）', '插件启用期间按插件名排序、确定性地注入 system 提示块（`[PluginRules]`），保证模型前缀缓存稳定'],
        ['生命周期钩子', '`hooks.json`', '启用且用户在详情页显式批准后，轮次结束事件触发本机命令'],
        ['MCP Apps 界面', '由 MCP 工具元数据声明', '工具调用时宿主在副面板渲染 `ui://` HTML 资源']
      ]),
      h3('技能：`skills/<skill>/SKILL.md`'),
      code('markdown', [
        '---',
        'name: weekly-report',
        'description: 根据本周 Git 提交与任务记录生成结构化中文周报。',
        '---',
        '',
        '# 周报生成',
        '',
        '1. 汇总本周提交与已完成任务。',
        '2. 按「本周完成 / 风险 / 下周计划」分三段输出。'
      ]),
      h3('子助手：`agents/<role>.md`'),
      code('markdown', [
        '---',
        'name: code-reviewer',
        'description: 审查改动并优先指出正确性与回归风险。',
        'mode: subagent',
        '---',
        '',
        '你是代码审查子助手：先看改动范围，再按风险排序给出结论。'
      ]),
      h3('规则：`rules/AGENTS.md`'),
      code('markdown', [
        '涉及插件仓库时，先读 plugin.json 与相关 SKILL.md，再给修改建议。',
        '输出结论前先核对清单字段与目录约定，不凭印象补全不存在的字段。'
      ]),
      p('规则正文按插件展示名排序拼装成一个 system 块，插在所有前导 system 消息之后；没有启用插件时零注入。')
    ]
  },
  {
    n: '05',
    id: 'mcp',
    kicker: 'MCP 连接',
    title: 'mcp.json：连接、凭据与授权',
    blocks: [
      p('`mcp.json` 使用标准 `mcpServers` 对象；顶层直接写多个服务器配置也会被接受。支持 `stdio`、`sse`、`streamable_http` 三种传输：写了 `url` 默认走 `streamable_http`，写了 `command` 默认走 `stdio`。'),
      code('json', [
        '{',
        '  "mcpServers": {',
        '    "context7": {',
        '      "transport": "streamable_http",',
        '      "url": "https://mcp.context7.com/mcp",',
        '      "authHint": "none"',
        '    },',
        '    "github": {',
        '      "transport": "streamable_http",',
        '      "url": "https://api.githubcopilot.com/mcp/",',
        '      "authHint": "oauth"',
        '    },',
        '    "local-helper": {',
        '      "transport": "stdio",',
        '      "command": "python3",',
        '      "args": ["${PLUGIN_ROOT}/server.py"],',
        '      "env": { "DATA_DIR": "${PLUGIN_DATA}" }',
        '    }',
        '  }',
        '}'
      ]),
      tbl(['字段', '说明'], [
        ['`transport`', '`stdio` / `sse` / `streamable_http`；缺省由 `url` 或 `command` 推断'],
        ['`command` / `args` / `env`', 'stdio 服务器启动参数与环境变量'],
        ['`url` / `headers`', '远程服务器地址与请求头'],
        ['`authHint`', '`none` / `oauth` / `credentials`；决定详情页给出「连接账号」「填写凭据」还是免配置'],
        ['`needsKey`', '布尔；为 `true` 时按需要凭据处理（等价 `authHint: credentials`）']
      ]),
      p('路径变量只在 `command`、`args`、`url`、`env` 与 `headers` 的值里替换：`${PLUGIN_ROOT}` 指向插件只读目录，`${PLUGIN_DATA}` 指向宿主为该插件准备的专属可写数据目录（也是 stdio 与钩子进程的工作目录）。'),
      p('插件托管的 MCP 服务器会以 `plugin-<插件名>-<服务器键>` 的名称同步到宿主连接表；在扩展中心里，它们与用户自建的「自定义外部连接（MCP）」分开管理。插件停用/卸载时，对应托管连接随之停用/清理。'),
      warn('不要把密钥写进插件文件',
        '`plugin.json` 与 `mcp.json` 不应包含真实 Token / 密钥。需要授权的服务器声明 `authHint: "oauth"` 或 `"credentials"`，由用户在插件详情页完成安全授权或填写凭据。')
    ]
  },
  {
    n: '06',
    id: 'apps',
    kicker: 'MCP Apps',
    title: '交互界面：MCP Apps（SEP-1865）',
    blocks: [
      p('插件想提供交互界面，不再写原生 SwiftUI 或私有 UI 契约，而是实现标准 **MCP App**：MCP 工具元数据声明 `_meta.ui.resourceUri`，宿主读取对应 `ui://` 资源并在副面板（`aux_pane`）里用 WebView 渲染自包含 HTML。'),
      code('json', [
        '{',
        '  "name": "render_board",',
        '  "description": "渲染看板视图",',
        '  "_meta": {',
        '    "ui": {',
        '      "resourceUri": "ui://my-app/index.html",',
        '      "title": "我的看板",',
        '      "entrypoints": ["aux_pane"]',
        '    }',
        '  }',
        '}'
      ]),
      p('界面资源通过 MCP `resources/read` 返回，`mimeType` 为 `text/html;profile=mcp-app`，内容为自包含 HTML（可内联脚本样式，不依赖外部资源）。宿主提供以下支持：'),
      ul(
        '**主题与布局**：宿主向 WebView 注入主题 CSS 变量（如 `--color-background-primary`、`--color-text-primary`、`--color-border-primary`），并随面板尺寸变化发送视口信息；',
        '**JSON-RPC 桥**：通过 `postMessage` 支持 `ui/initialize`、`tools/call`、`ui/message`、`ui/open-link`；面板按握手状态补发缓存的工具通知；',
        '**工具事件实时同步**：模型发起工具调用、参数增量累积与工具结果落地时，宿主实时通知当前界面；同一资源 URI 下的多个工具名称会聚合匹配；',
        '**仅界面内可用工具**：在工具元数据上设置 `_meta.ui.visibility = ["app"]`，该工具只在界面内可调，不占用模型上下文工具预算。'
      ),
      p('宿主侧路由面：`GET /api/mcp-apps`（可用 Apps 列表）、`GET /api/mcp-apps/{server_id}/resource`（读资源并返回解析后的 HTML）、`POST /api/mcp-apps/{server_id}/call`（代替界面调用工具）。'),
      note('示例骨架',
        '创建一个 MCP 服务器，给工具加 `_meta.ui.resourceUri`，在 `resources/read` 返回一段读取 `window.parent.postMessage` 发 `ui/initialize` 的 HTML 即可跑通最小界面；随后按需接入 `tools/call` 与 `ui/message`。')
    ]
  },
  {
    n: '07',
    id: 'hooks',
    kicker: '生命周期钩子',
    title: 'hooks.json：显式批准后才执行',
    blocks: [
      p('钩子用于轮次结束后的本机自动化（例如归档、通知、记录）。当前仅放行 `run_finished` 事件：启用插件后在详情页打开「允许运行生命周期钩子」开关，宿主才会在轮次收尾时执行声明命令。'),
      code('json', [
        '{',
        '  "hooks": [',
        '    {',
        '      "event": "run_finished",',
        '      "command": "python3",',
        '      "args": ["${PLUGIN_ROOT}/notify.py"],',
        '      "timeout_seconds": 5',
        '    }',
        '  ]',
        '}'
      ]),
      tbl(['字段', '说明'], [
        ['`event`', '仅支持 `run_finished`；其它事件被忽略'],
        ['`command` / `args`', '本机命令与参数，支持 `${PLUGIN_ROOT}` / `${PLUGIN_DATA}`'],
        ['`timeout_seconds`', '缺省 5 秒，范围 0.5–15 秒；超时强杀']
      ]),
      p('执行约束：只有**已启用且已批准**的插件会被执行；进程环境经白名单脱敏（不继承 API Key / SECRET_KEY）；工作目录是插件专属数据目录；`stdin` 收到本次轮次事件的 JSON 负载；非零退出或超时只记日志、不阻断主对话。')
    ]
  },
  {
    n: '08',
    id: 'install',
    kicker: '安装与中心',
    title: '安装、商店与启用管理',
    blocks: [
      p('扩展中心以插件为第一主入口，聚合「已安装插件 + 精选插件商店」，并保留自定义 MCP 连接、技能与 Agents 的聚合视图。三通道安装：'),
      tbl(['通道', '做什么'], [
        ['精选商店', '内置 15 个精选插件（覆盖 `developer` / `productivity` / `design` / `search` / `data` / `creative`），一键安装并自动启用，如 Context7 文档检索、GitHub、Notion、飞书文档、Figma 设计稿、Linear、Playwright、Supabase、Sentry、Exa、Hugging Face、Obsidian、Blender、Git 仓库助手、Excalidraw 手绘白板'],
        ['Git 仓库', '在扩展中心「从 Git 仓库安装插件…」填写仓库地址与可选子路径；克隆后校验不存在逃逸插件目录的符号链接'],
        ['本地文件夹', '「从本地文件夹安装插件…」选择已有插件目录，复制进 `~/.botchat/plugins/<name>/`']
      ]),
      p('**发现优先级**（后者覆盖前者）：项目祖先目录的 `.agents/plugins/`（自远及近，近者覆盖远者）→ 兼容用户目录 `~/.agents/plugins/` → 用户目录 `~/.botchat/plugins/`。插件启用状态、钩子批准与安装来源存在宿主状态覆盖层，不改插件目录本身。'),
      p('插件详情页支持：查看能力清单与数量、启用/停用、填写凭据、连接账号或重新登录、重启连接、允许生命周期钩子、在 Finder 打开插件目录、卸载插件及其托管连接。'),
      p('Agent 侧新增内置只读工具 `plugin_search`：可按关键词与分类检索已安装插件与精选商店，用于推荐插件或确认某个集成是否已安装；`/create-plugin` 技能可按规范生成新的 Agent Bundle 目录。'),
      note('加不完的能力：先用 `plugin_search` 找，再写',
        '如果只是接一个已有 MCP/技能/规则，优先查精选商店；需要自定义流程时再写 `plugin.json` + 对应能力文件，不必复制整个模板。')
    ]
  },
  {
    n: '09',
    id: 'debug',
    kicker: '排障',
    title: '排障：现象 → 原因 → 处置',
    blocks: [
      tbl(['现象', '原因', '处置'], [
        ['扩展中心看不到我的插件', '目录不在发现根，或缺少可解析的 `plugin.json`', '确认放在 `~/.botchat/plugins/<slug>/`、项目 `.agents/plugins/` 或 `~/.agents/plugins/`；检查 `plugin.json` 语法（JSONC 允许注释与尾逗号）'],
        ['技能不在 `/` 菜单', '`skills/` 下缺少 `<skill>/SKILL.md` 或 frontmatter 缺字段', '按 `skills/<skill>/SKILL.md` 放置，补 `name` 与 `description`'],
        ['子助手没出现', '`agents/` 下不是直接 `.md`，或文件名是 `README`/`index` 等忽略名', '改为 `agents/<role>.md`'],
        ['规则没有注入', '插件被停用，或规则不叫 `AGENTS.md`', '在详情页启用插件；规则放 `rules/AGENTS.md`（或 `rules/*.md`）'],
        ['MCP 连接不可用', '需要 OAuth 授权或凭据尚未填写', '在详情页点「连接账号」「填写凭据」或「重启连接」；状态标签会提示待授权 / 授权失效 / 待填凭据'],
        ['MCP 工具调用后没界面', '工具元数据缺 `_meta.ui.resourceUri`，或 `resources/read` 未返回 `text/html;profile=mcp-app`', '补齐 `_meta.ui` 声明与资源返回；确认副面板可打开'],
        ['钩子没有运行', '未在详情页打开「允许运行生命周期钩子」，或事件不是 `run_finished`', '打开批准开关；确认 `hooks.json` 事件与命令字段'],
        ['旧插件安装失败 / 无能力', '仍是 Extensions v2 的 `manifest.json` 结构', '改写为 Agent Bundle：`plugin.json` + `skills/` / `mcp.json` / `agents/` / `rules/` / `hooks.json`'],
        ['Git 仓库安装被拒', '仓库内含指向插件目录外的符号链接，或地址/子路径不对', '移除逃逸链接；核对仓库地址与子路径']
      ]),
      note('直接用 /create-plugin 起步',
        '拿不准目录结构时，在输入框敲 `/create-plugin`，按提示给出插件名与所需能力（技能 / MCP / 子助手 / 规则 / 钩子 / MCP Apps），Agent 会按本页约定生成目录并做 JSON 校验。')
    ]
  }
]
</script>
