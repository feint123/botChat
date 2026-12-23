<script setup>
// 事实来源：docs/orchestration-platform.md、serverSide/app/orchestration/
// （resilience.py / gate.py / webhooks.py / webhook_providers.py / dispatch.py）、
// clientSide .../Features/Orchestration（DAG 视图、外部触发页签、决策门）。
const nodes = [
  { k: '触发', t: 'GitHub · issue opened', s: '或 定时 · Linear · 通用 Webhook' },
  { k: '执行', t: '内置 Agent 或 ACP 外部助手', s: '超时 · 退避重试 · 重启恢复' },
  { k: '决策门', t: '等你点头', s: '放行 · 选方案 · 带意见打回', wait: true },
  { k: '验收', t: 'Worktree 合并闸门', s: '逐行 diff 回传 · 产物抽屉' }
]

const points = [
  { t: '一句话生成草稿', d: '选现成模板、开空白或一句话描述，AI 生成可编辑 DAG；先落草稿，不会偷偷开跑。' },
  { t: '决策门会停', d: '需要拍板的节点停在 Decision Gate：放行、选方案或带修改意见打回重做；手机上也能处理未决事项。' },
  { t: '节点有韧性', d: '节点有超时、指数退避重试与有界打回循环；服务重启后自动恢复，运行中可按 Harness 换助手接力。' },
  { t: '触发有据', d: '模板、定时任务、GitHub / Linear Webhook 都能拉起流程；签名校验加幂等投递，重复事件不会重复跑。' }
]
</script>

<template>
  <section class="block" id="orchestration">
    <div class="wrap">
      <p class="kicker">ORCHESTRATION</p>
      <h2>把重复的流程交给编排中心。</h2>
      <p class="lead rv">一句话生成可编辑 DAG，节点按依赖推进；要拍板的节点停在决策门，桌面或手机上直接批。</p>

      <div class="orch rv">
        <div class="orch-bar">
          <span class="dots" aria-hidden="true"><span></span><span></span><span></span></span>
          <span class="orch-title">流程工作台 · 1.1.57 发布流水线</span>
          <span class="orch-badge">1 个决策门待处理</span>
        </div>
        <ol class="orch-flow">
          <li v-for="n in nodes" :key="n.k" class="orch-node" :class="{ wait: n.wait }">
            <span class="nd-k">{{ n.k }}</span>
            <p class="nd-t">{{ n.t }}</p>
            <p class="nd-s">{{ n.s }}</p>
          </li>
        </ol>
      </div>

      <div class="orch-points rv">
        <div v-for="p in points" :key="p.t" class="orch-pt">
          <p class="op-t">{{ p.t }}</p>
          <p>{{ p.d }}</p>
        </div>
      </div>
    </div>
  </section>
</template>
