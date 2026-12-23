<script setup>
const steps = [
  { n: '01', title: '说需求', desc: '在会话里说你要什么，不用拆步骤、不用写流程；可从空态场景卡开始，或 @ 点名插件与外部助手。', link: true },
  { n: '02', title: '拆解并合成', desc: '主 Agent 拆成子任务，现场合成子 Agent 并行跑；每人一枚活动胶囊显示在做什么。', link: true },
  { n: '03', title: '汇聚交付', desc: '子结果自动投递、汇聚成一份结果；失败给人话标题，机读细节折叠；改动落在变更面板里，可审查、可撤销。', link: false }
]
</script>

<template>
  <section class="block" id="flow">
    <div class="wrap">
      <p class="kicker">WORKFLOW</p>
      <h2>三步，从一句话到一份结果。</h2>
      <p class="lead rv">父会话不阻塞等待，子 Agent 结果自动投递回来；需要拍板的地方会停下来问你，不会替你决定。</p>
      <div class="flow rv">
        <div v-for="s in steps" :key="s.n" class="step">
          <div class="n">{{ s.n }}</div>
          <h3>{{ s.title }}</h3>
          <p>{{ s.desc }}</p>
          <span v-if="s.link" class="ln"></span>
        </div>
      </div>
    </div>
  </section>
</template>
