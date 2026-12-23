<script setup>
import stickerCurious from '../assets/sticker-8.webp'

// 每条能力都有一手来源，改文案前先在产品仓库核对：
// - 编排/权限/沙盒：serverSide/app/agui、security/sandbox、security/permissions
// - 模型路由/思考深度：ChatComposerModelSwitcher + services/decision
// - 副面板/列：WorkspaceColumnModel + docs/workspace-column-band.md
// - 插件/MCP Apps：serverSide/app/plugins、mcp/apps.py、agui/mcp_app_artifacts.py
// - 记忆/变更：agui/memory_scopes.py、services/turn_diff_apply.py
// - 定时/技能/ACP/桌面：scheduler、skills、acp、macuse
// 图形按子元素顺序平铺成 shapes，避免 paths/rects 分组导致渲染顺序改变
const cards = [
  {
    shapes: [
      { tag: 'path', d: 'M4 6h6M4 12h10M4 18h6' },
      { tag: 'circle', cx: '18', cy: '6', r: '2.4' },
      { tag: 'circle', cx: '18', cy: '18', r: '2.4' }
    ],
    title: '群聊式编排',
    tag: '并行',
    desc: '主 Agent 拆解需求，现场合成子 Agent 并行执行；子 Agent 以 @名字 发言，活动胶囊实时显示在做什么，结果自动投递汇聚，父会话不阻塞等待。'
  },
  {
    shapes: [
      { tag: 'path', d: 'M12 3l7 3v5c0 4.4-2.9 8-7 10-4.1-2-7-5.6-7-10V6z' },
      { tag: 'path', d: 'M9 12l2 2 4-4' }
    ],
    title: '会话级权限三档',
    tag: '输入条切换',
    desc: '手动确认 · 出箱即问；智能托管 · 安全可逆操作自动放行，越界、删除或高危命令拦截问你；完全自动 · 除系统安全黑名单外全程不打扰。'
  },
  {
    shapes: [
      { tag: 'rect', x: '4', y: '4', width: '16', height: '12', rx: '2' },
      { tag: 'path', d: 'M8 9l2 2 4-4M4 20h16' }
    ],
    title: '内核沙盒与决策卡',
    desc: '命令执行接入 macOS Seatbelt 内核沙盒；文件越界、高危命令与 ACP 审批都在卡片上解决，答复作为独立段落注入本轮；已记住的权限可撤销。'
  },
  {
    shapes: [
      { tag: 'path', d: 'M5 5l7 7-7 7M12 19h7' }
    ],
    title: '自动路由与思考深度',
    desc: 'Auto 按任务难度自动匹配模型与思考深度；OAuth、API Key 或本机 Ollama 都能接入，自定义模型、预算与用量在设置里集中管理。'
  },
  {
    shapes: [
      { tag: 'rect', x: '3.5', y: '4', width: '7', height: '16', rx: '1.5' },
      { tag: 'rect', x: '13.5', y: '4', width: '7', height: '16', rx: '1.5' }
    ],
    title: '副面板工作区',
    desc: '对话流恒为主列；文件预览、变更、子会话、待办、浏览器、插件面板与 MCP App 按需开成副列，随来源出现与收起，支持拖宽、最大化与快捷键。'
  },
  {
    shapes: [
      { tag: 'path', d: 'M6 3h9l4 4v14H6z' },
      { tag: 'path', d: 'M15 3v4h4M9.5 13h6M9.5 16.5h4' }
    ],
    title: '插件体系',
    tag: 'Agent Bundle v3',
    desc: '一个目录就是插件：plugin.json 加上技能、MCP 连接、子助手、规则与钩子。扩展中心内置 15 个精选插件，支持精选商店 / Git 仓库 / 本地文件夹安装，兼容 Codex、Claude 与 Antigravity 清单。'
  },
  {
    shapes: [
      { tag: 'rect', x: '3.5', y: '4.5', width: '17', height: '15', rx: '2' },
      { tag: 'path', d: 'M3.5 9h17M9 19.5V9' }
    ],
    title: 'MCP Apps 交互界面',
    tag: 'SEP-1865',
    desc: '工具声明 ui:// 资源即可获得界面：在副面板或对话流内联卡片里渲染，自动跟随主题与尺寸，工具调用与结果实时同步。'
  },
  {
    shapes: [
      { tag: 'circle', cx: '12', cy: '12', r: '7.5' },
      { tag: 'path', d: 'M12 8.5V12l2.5 2' }
    ],
    title: '记忆与上下文治理',
    desc: '记忆落盘为 Markdown（user / memory / orchestration 三级），可查看近期变更并一键撤销；长对话自动压缩历史、微压缩旧工具输出，保留最近文件与任务线索。'
  },
  {
    shapes: [
      { tag: 'path', d: 'M4 18V9l8-5 8 5v9' },
      { tag: 'path', d: 'M4 18h16M9 18v-5h6v5' }
    ],
    title: '每轮变更可审查',
    desc: '每轮回答都带该轮 base→head 的变更块：改动文件数与 ±N 点开就是同一份 diff，可撤销或重新应用；工作树改动还能另存分支或合并。'
  },
  {
    shapes: [
      { tag: 'circle', cx: '12', cy: '12', r: '8' },
      { tag: 'path', d: 'M12 7v5l3 2' }
    ],
    title: '定时任务与技能',
    desc: '定时任务到点在自己的执行会话里跑，暂停、立即运行、编辑与删除都在侧栏；技能按预算渐进加载，输入 / 唤起，@ 可点名插件与外部助手。'
  },
  {
    shapes: [
      { tag: 'path', d: 'M7 4h10v6a5 5 0 0 1-10 0zM9 20h6M12 15v5' }
    ],
    title: 'ACP 外部助手',
    desc: '把 Claude Code、Codex、Gemini CLI、OpenCode 等外部代理接成子 Agent：三档自治、Worktree 隔离与合并验收卡，也能在编排节点里按 Harness 路由。'
  },
  {
    shapes: [
      { tag: 'rect', x: '3', y: '5', width: '18', height: '11', rx: '2' },
      { tag: 'path', d: 'M9 20h6M12 16v4M7 10l2 2 4-4' }
    ],
    title: '桌面操作',
    tag: 'mac_use',
    desc: '需要看屏操作其它 App 时，主 Agent 派出一个桌面子 Agent（同会话单并发）：先观察窗口，再动作并读回验证；高危步骤仍然停下来问你。'
  }
]
</script>

<template>
  <section class="block" id="caps">
    <div class="wrap">
      <p class="kicker">CAPABILITIES</p>
      <h2>过程可见，结果可收。</h2>
      <p class="lead rv caps-lead">主 Agent 与子 Agent 的消息出现在同一条时间线上。谁在干什么、卡在哪里，都看得见，也都能追问。
        <img class="sticker st-caps" :src="stickerCurious" alt="" aria-hidden="true" loading="lazy" decoding="async" width="96" height="92">
      </p>
      <div class="grid caps-grid">
        <div v-for="c in cards" :key="c.title" class="card rv">
          <svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.5" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true"><template v-for="(s, i) in c.shapes" :key="i"><path v-if="s.tag === 'path'" :d="s.d" /><rect v-else-if="s.tag === 'rect'" :x="s.x" :y="s.y" :width="s.width" :height="s.height" :rx="s.rx" /><circle v-else :cx="s.cx" :cy="s.cy" :r="s.r" /></template></svg>
          <h3>{{ c.title }}<span v-if="c.tag" class="tag">{{ c.tag }}</span></h3>
          <p>{{ c.desc }}</p>
        </div>
      </div>
      <p class="caps-foot rv">另有 9 套内置主题与 46 个语义角色、76 套设计系统 token，以及一个可看进度 / 发消息 / 批待答 / 中断 / 发起会话的 iOS 遥控端。</p>
    </div>
  </section>
</template>
