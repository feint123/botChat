<script setup>
import { PLUGINS_DOC_URL } from '../lib/release.js'

// 事实来源：serverSide/app/plugins/manifest.py（plugin.json 与兼容清单）、
// serverSide/app/plugins/marketplace_catalog.json（15 个精选插件）、
// serverSide/app/mcp/apps.py 与 agui/mcp_app_artifacts.py（MCP Apps 副面板 + 内联卡片）。
const points = [
  {
    shapes: [
      { tag: 'path', d: 'M6 3h9l4 4v14H6z' },
      { tag: 'path', d: 'M15 3v4h4M9.5 13h6M9.5 16.5h4' }
    ],
    title: '一个目录 + plugin.json',
    desc: 'Agent Bundle 插件就是一个目录：plugin.json 写展示名、分类与开场白，其余按目录约定放入即可，无需 SDK 或编译，落盘热加载。也兼容 Codex / Claude / Antigravity 清单。'
  },
  {
    shapes: [
      { tag: 'rect', x: '3.5', y: '4.5', width: '17', height: '15', rx: '2' },
      { tag: 'path', d: 'M3.5 9h17M9 19.5V9' }
    ],
    title: '六类能力',
    desc: 'skills/<skill>/SKILL.md 进斜杠菜单；mcp.json 接托管 MCP 连接；agents/<role>.md 当子助手；rules/AGENTS.md 启用即注入；hooks.json 显式批准后运行；MCP App 声明交互界面。'
  },
  {
    shapes: [
      { tag: 'path', d: 'M8 4H5.5A1.5 1.5 0 0 0 4 5.5v13A1.5 1.5 0 0 0 5.5 20H8M16 4h2.5A1.5 1.5 0 0 1 20 5.5v13a1.5 1.5 0 0 1-1.5 1.5H16M12 3v18' }
    ],
    title: 'MCP Apps 交互界面',
    desc: '交互界面走标准 MCP Apps（SEP-1865）：工具声明 ui:// 资源，宿主在副面板或对话流内联卡片里渲染自包含 HTML，自动跟随主题与尺寸，工具调用与结果实时同步。'
  },
  {
    shapes: [
      { tag: 'circle', cx: '12', cy: '12', r: '3.2' },
      { tag: 'path', d: 'M12 3v3M12 18v3M3 12h3M18 12h3M5.6 5.6l2.1 2.1M16.3 16.3l2.1 2.1M18.4 5.6l-2.1 2.1M7.7 16.3l-2.1 2.1' }
    ],
    title: '商店 / Git / 本地安装',
    desc: '扩展中心内置 15 个精选插件（GitHub、Notion、Figma、Linear、Excalidraw…），一键安装启用；也支持从 Git 仓库或本地文件夹安装，兼容 botChat、Codex、Antigravity 与 Claude 插件仓库。'
  }
]
</script>

<template>
  <section class="block" id="plugins">
    <div class="wrap">
      <p class="kicker">PLUGINS</p>
      <h2>不够用，就自己接。</h2>
      <p class="lead rv">插件是极简 Agent Bundle：一个目录加一份清单，接入技能、MCP 连接、子助手、规则与交互界面。</p>

      <div class="grid">
        <div v-for="p in points" :key="p.title" class="card rv">
          <svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.5" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true"><template v-for="(s, i) in p.shapes" :key="i"><path v-if="s.tag === 'path'" :d="s.d" /><rect v-else-if="s.tag === 'rect'" :x="s.x" :y="s.y" :width="s.width" :height="s.height" :rx="s.rx" /><circle v-else :cx="s.cx" :cy="s.cy" :r="s.r" /></template></svg>
          <h3>{{ p.title }}</h3>
          <p>{{ p.desc }}</p>
        </div>
      </div>

      <div class="pl-more rv">
        <div class="pl-samples">
          <p class="pl-samples-t">目录约定一览</p>
          <ul>
            <li><code>skills/&lt;skill&gt;/SKILL.md</code><span>工作流 SOP，自动进入 / 菜单</span></li>
            <li><code>mcp.json</code><span>标准 MCP 连接与授权提示</span></li>
            <li><code>agents/&lt;role&gt;.md</code><span>可委派的专家子助手</span></li>
            <li><code>rules/AGENTS.md</code><span>启用期间自动注入的规则</span></li>
            <li><code>hooks.json</code><span>轮次结束钩子（默认需批准）</span></li>
          </ul>
        </div>
        <div class="pl-cta">
          <p>从 GitHub 到 Notion 与 Figma：先在扩展中心的精选商店挑一个，再按同一目录约定写自己的插件；也可以直接在应用里敲 <code>/create-plugin</code> 生成。</p>
          <a class="btn btn-p" :href="PLUGINS_DOC_URL">查看插件开发文档
            <svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.5" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true"><path d="M5 12h13m0 0-5-5m5 5-5 5"/></svg>
          </a>
        </div>
      </div>
    </div>
  </section>
</template>
