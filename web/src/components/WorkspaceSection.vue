<script setup>
// WorkspaceSection：section#workspace 界面示意（数据驱动）。
// 事实来源：clientSide/botChat/botChat/Features/Chat（聊天模式对话流、活动胶囊、
// AskUserQuestionDock）、Features/Conversations（侧栏智能分组「待你确认 / 正在运行」）、
// ChatComposerView+ComposerBar（底行控件：权限胶囊、上下文环、模型/思考深度）、
// Features/Changes + WorkspaceColumnModel（副面板「变更」）。
// class 契约（样式来自 workspace.css）：
// .ws-win / .ws-bar / .ws-dots / .ws-title / .ws-state / .ws-cols
// .ws-sess / .ws-tools / .ws-new / .ws-layout / .ws-gcap / .ws-more / .ws-me / .ws-face / .ws-gear
// .ws-flow / .ws-tl-hd / .ws-tl-t / .ws-tl-s / .ws-tl / .ws-meta / .ws-dot / .ws-who2 / .ws-role / .ws-time
// .ws-body / .ws-sub / .ws-substat / .ws-act / .ws-msg-user / .ws-ask
// .ws-cmp / .ws-box / .ws-ph / .ws-crow / .ws-plus / .ws-pill / .ws-gap / .ws-stop
// .ws-insp / .ws-ibar / .ws-chip / .ws-ctx / .ws-task / .ws-tc / .ws-status / .ws-actions / .ws-note

const layoutRects = [
  { x: '4', y: '4', w: '7', h: '16', rx: '1.5' },
  { x: '13', y: '4', w: '7', h: '16', rx: '1.5' }
]
const faceRects = [{ x: '4', y: '8', w: '16', h: '11', rx: '3' }]
const facePaths = ['M12 4v4M9 13h.01M15 13h.01']
const gearCircle = { cx: '12', cy: '12', r: '3' }
const gearPaths = ['M19 12a7 7 0 0 0-.1-1.2l2-1.5-2-3.4-2.3 1a7 7 0 0 0-2-1.2L14.2 3h-4l-.4 2.7a7 7 0 0 0-2 1.2l-2.3-1-2 3.4 2 1.5a7 7 0 0 0 0 2.4l-2 1.5 2 3.4 2.3-1a7 7 0 0 0 2 1.2l.4 2.7h4l.4-2.7a7 7 0 0 0 2-1.2l2.3 1 2-3.4-2-1.5c.06-.4.1-.8.1-1.2z']
const filePaths = ['M6 3h8l4 4v14H6z', 'M14 3v4h4']

const groups = [
  {
    name: '待你确认',
    count: 1,
    items: [
      { title: '重写官网主页', meta: '待确认', waiting: true, active: true }
    ]
  },
  {
    name: '正在运行',
    count: 1,
    items: [
      { title: '跑 1.1.57 全量门禁', meta: '1m 37s' }
    ]
  },
  {
    name: 'botChatRelease',
    count: 2,
    items: [
      { title: '对齐 1.1.57 更新日志', meta: '22:30' },
      { title: '修发布脚本', meta: '刚刚' }
    ]
  },
  {
    name: '未分类',
    count: 15,
    items: [
      { title: '写发布说明初稿', meta: '2天前' }
    ]
  },
  { name: '已归档', items: [] }
]

const subs = [
  {
    dot: 'done',
    who: '@资料核对',
    time: '00:15',
    body: '核对完 1.1.57 的全部变更，补齐 4 条可写事实。',
    status: '完成 · 3 个步骤 · 8s'
  },
  {
    dot: 'done',
    who: '@文案',
    time: '00:15',
    body: '已重写 Hero 与 12 张能力卡，字数比旧稿少三成。',
    status: '完成 · 2 个步骤 · 34s'
  },
  {
    dot: 'done',
    who: '@构建验收',
    time: '00:15',
    body: '构建通过：无外链、渲染节点正常、390 / 1280 无横向溢出。',
    status: '完成 · 4 个步骤 · 22s'
  }
]

const askOptions = [
  { label: '单独开一区', rec: true, selected: false },
  { label: '并进能力卡', rec: false, selected: false }
]

const changes = [
  { path: 'WorkspaceSection.vue', delta: '+88 -41' },
  { path: 'CapsSection.vue', delta: '+62 -18' },
  { path: 'OrchestrationSection.vue', delta: '新建' },
  { path: 'index.html', delta: '+120 -96' }
]

const ibarFirst = [
  { rects: [], paths: ['M4 20l1-4L16.5 4.5a2.1 2.1 0 0 1 3 3L8 19l-4 1z'] },
  { rects: [], paths: ['M6 9l6 6 6-6'] },
  {
    rects: [{ x: '9', y: '9', w: '11', h: '11', rx: '2' }],
    paths: ['M5 15V5a1 1 0 0 1 1-1h9']
  }
]
const xpPaths = ['M9 4H4v5M15 4h5v5M9 20H4v-5M15 20h5v-5']
</script>

<template>
<section class="block" id="workspace">
  <div class="wrap">
    <p class="kicker">WORKSPACE</p>
    <h2>一个窗口，对话流 + 副面板。</h2>
    <p class="lead rv">主列始终是对话流：主 Agent 与子 Agent 都在同一条流里发言，活动胶囊实时显示它在做什么。文件预览、变更、子会话、待办与插件面板按需开成副列。</p>
    <div class="ws-win rv" role="img" aria-label="botChat 工作区示意：左侧会话分组，中间对话流与输入条，右侧变更副面板">
      <div class="ws-bar">
        <span class="ws-dots" aria-hidden="true"><span v-for="n in 3" :key="n"></span></span>
        <span class="ws-title">botChat · botChatRelease</span>
        <span class="ws-state">embedded server · ready</span>
      </div>
      <div class="ws-cols">
        <div class="ws-sess">
          <div class="ws-tools">
            <span class="ws-new">+</span>
            <span class="ws-layout">
              <svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.5" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true"><rect v-for="(r, i) in layoutRects" :key="i" :x="r.x" :y="r.y" :width="r.w" :height="r.h" :rx="r.rx" /></svg>
            </span>
          </div>
          <template v-for="g in groups" :key="g.name">
            <p class="ws-gcap">{{ g.count ? `${g.name} ${g.count}` : g.name }} <span class="tri">▾</span></p>
            <ul v-if="g.items.length">
              <template v-for="it in g.items" :key="it.title">
                <li v-if="it.active" class="on"><span class="t">{{ it.title }}</span><span class="m">{{ it.meta }}</span></li>
                <li v-else-if="it.waiting" class="wait"><span class="t">{{ it.title }}</span><span class="m">{{ it.meta }}</span></li>
                <li v-else><span class="t">{{ it.title }}</span><span class="m">{{ it.meta }}</span></li>
              </template>
            </ul>
            <p v-if="g.name === '未分类'" class="ws-more">显示更多会话 还有 14 条</p>
          </template>
          <div class="ws-me">
            <span class="ws-face" aria-hidden="true">
              <svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.6" stroke-linecap="round" stroke-linejoin="round"><rect v-for="(r, i) in faceRects" :key="i" :x="r.x" :y="r.y" :width="r.w" :height="r.h" :rx="r.rx" /><path v-for="(d, i) in facePaths" :key="'p' + i" :d="d" /></svg>
            </span>botChat<span class="ws-gear">
              <svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.5" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true"><circle :cx="gearCircle.cx" :cy="gearCircle.cy" :r="gearCircle.r" /><path v-for="(d, i) in gearPaths" :key="i" :d="d" /></svg>
            </span>
          </div>
        </div>
        <div class="ws-flow">
          <div class="ws-tl-hd">
            <p class="ws-tl-t">重写官网主页</p>
            <p class="ws-tl-s">群聊式协作 · 待你确认后继续</p>
          </div>
          <div class="ws-tl">
            <div class="ws-msg-user"><p>主页内容跟 1.1.57 对不上了：把插件、权限、编排这些新能力写进去，别写没做的。</p></div>

            <div class="ws-meta">
              <span class="ws-dot done" aria-hidden="true"></span>
              <span class="ws-who2">botChat</span>
              <span class="ws-role">主 Agent</span>
              <span class="ws-time">00:12</span>
            </div>
            <p class="ws-body">拆成三块并行做：核对能力清单、重写文案、跑构建验收。</p>

            <template v-for="s in subs" :key="s.who">
              <div class="ws-sub">
                <div class="ws-meta">
                  <span :class="['ws-dot', s.dot]" aria-hidden="true"></span>
                  <span class="ws-who2">{{ s.who }}</span>
                  <span class="ws-role">子 Agent</span>
                  <span class="ws-time">{{ s.time }}</span>
                </div>
                <p class="ws-body">{{ s.body }}</p>
                <span v-if="s.activity" class="ws-act"><i aria-hidden="true"></i>{{ s.activity }}</span>
                <p v-else class="ws-substat"><span class="ws-dot done" aria-hidden="true"></span>{{ s.status }}</p>
              </div>
            </template>

            <div class="ws-ask">
              <div class="ws-ask-h"><span class="q" aria-hidden="true">?</span><span>需要你拍板</span><span class="ws-ask-tag">必填</span></div>
              <p class="ws-ask-q">「编排与自动化」要在主页单独开一区，还是并进能力卡？</p>
              <ul class="ws-ask-opts">
                <li v-for="o in askOptions" :key="o.label" :class="{ on: o.selected }">
                  <span class="rd" aria-hidden="true"></span>{{ o.label }}<span v-if="o.rec" class="rec">推荐</span>
                </li>
              </ul>
              <p class="ws-ask-ft">⌘↩ 提交 · Esc 取消</p>
            </div>

            <div class="ws-status wait">
              <span class="ws-dot run" aria-hidden="true"></span>等待你确认 · 已暂停
            </div>
          </div>
          <div class="ws-cmp">
            <div class="ws-box">
              <span class="ws-ph">上面还有 1 个待你确认的提示，先处理完就能发送</span>
              <div class="ws-crow">
                <span class="ws-plus">+</span>
                <span class="ws-pill perm">智能托管</span>
                <span class="ws-gap"></span>
                <span class="ws-pill ctx">24%</span>
                <span class="ws-pill">Auto ▾</span>
                <span class="ws-send">↑</span>
              </div>
            </div>
          </div>
        </div>
        <div class="ws-insp">
          <div class="ws-ibar">
            <svg v-for="(c, ci) in ibarFirst" :key="ci" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.5" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true"><rect v-for="(r, ri) in c.rects" :key="'r' + ri" :x="r.x" :y="r.y" :width="r.w" :height="r.h" :rx="r.rx" /><path v-for="(d, di) in c.paths" :key="'p' + di" :d="d" /></svg>
            <span class="xp">
              <svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.5" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true"><path v-for="d in xpPaths" :key="d" :d="d" /></svg>
            </span>
          </div>
          <div class="ws-chip">
            <span class="tx">变更 · 本轮</span>
            <span class="bd"></span>
            <span class="cx">×</span>
          </div>
          <div class="ws-ctx">上下文：1.1.57 更新日志与源码<span class="more">显示完整消息</span></div>
          <div class="ws-task">
            <span class="ws-dot done" aria-hidden="true"></span>
            <span class="tt">重写官网主页</span>
            <span class="ws-time">00:15</span>
          </div>
          <p class="ws-body">本轮已落盘 4 个文件，点开看的就是这同一份 diff。</p>
          <div v-for="f in changes" :key="f.path" class="ws-tc">
            <div class="r1">
              <svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.5" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true"><path v-for="d in filePaths" :key="d" :d="d" /></svg>
              <span class="ws-path">{{ f.path }}</span>
              <span class="ws-delta">{{ f.delta }}</span>
            </div>
          </div>
          <p class="ws-sum">4 个文件 · +270 −155 · 保留 7 天</p>
          <div class="ws-status wait">
            <span class="ws-dot run" aria-hidden="true"></span>待你确认后继续
          </div>
          <div class="ws-actions"><span>查看完整 diff</span></div>
        </div>
      </div>
    </div>
    <p class="ws-note">界面示意 · 非实时</p>
  </div>
</section>
</template>
