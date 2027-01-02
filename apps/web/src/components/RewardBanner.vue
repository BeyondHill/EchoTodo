<script setup lang="ts">
import { computed } from 'vue';
import type { Reward, Workspace } from '../domain/model.ts';
import { useWorkspaceI18n } from '../i18n/workspace.ts';

const props = withDefaults(
  defineProps<{
    reward: Reward;
    state: Workspace;
    saving?: boolean;
    compact?: boolean;
    editable?: boolean;
  }>(),
  {
    saving: false,
    compact: false,
    editable: false,
  },
);

const emit = defineEmits<{
  redeem: [reward: Reward];
  edit: [reward: Reward];
}>();

const { tx, fmtRewardProgress } = useWorkspaceI18n();
const progress = computed(() => fmtRewardProgress(props.state, props.reward));
const percent = computed(() => Math.round(progress.value.ratio * 100));
</script>

<template>
  <div
    class="reward-banner"
    :class="{ unlocked: progress.unlocked, compact }"
  >
    <div class="reward-banner-main">
      <div class="reward-banner-head">
        <span class="reward-banner-badge">
          {{ progress.unlocked ? tx('✨ 已达成可兑现', '✨ Ready to Redeem', '✨ 達成・交換可能', '✨ 달성 · 교환 가능') : tx('🎁 阶段奖励', '🎁 Milestone Reward', '🎁 ご褒美目標', '🎁 단계 보상') }}
        </span>
        <strong class="reward-banner-title">{{ reward.title }}</strong>
      </div>
      <div class="reward-banner-progress">
        <div class="reward-bar-track" aria-hidden="true">
          <div class="reward-bar-fill" :style="{ width: `${percent}%` }"></div>
        </div>
        <span class="reward-bar-label">{{ progress.label }}</span>
      </div>
    </div>
    <div class="reward-banner-actions">
      <button
        v-if="reward.status === 'active' && progress.unlocked"
        type="button"
        class="reward-redeem-btn"
        :disabled="saving"
        @click.stop.prevent="emit('redeem', reward)"
      >
        {{ tx('✨ 兑现奖励', '✨ Redeem', '✨ ご褒美を交換', '✨ 보상 교환') }}
      </button>
      <button
        v-else-if="editable && reward.status === 'active'"
        type="button"
        class="text-button reward-edit-btn"
        :disabled="saving"
        @click.stop.prevent="emit('edit', reward)"
      >
        {{ tx('调整', 'Edit', '調整', '조정') }}
      </button>
    </div>
  </div>
</template>

<style scoped>
.reward-banner {
  display: flex;
  align-items: center;
  justify-content: space-between;
  gap: 12px;
  flex-wrap: wrap;
  padding: 10px 14px;
  border-radius: 12px;
  border: 1px solid color-mix(in srgb, #b57f24 24%, var(--line));
  background: color-mix(in srgb, #f5c96b 10%, var(--page));
}
.reward-banner.unlocked {
  border-color: color-mix(in srgb, #b57f24 55%, var(--line));
  background: color-mix(in srgb, #f5c96b 18%, var(--page));
}
.reward-banner.compact {
  padding: 8px 10px;
  gap: 8px;
}
.reward-banner-main {
  flex: 1 1 200px;
  min-width: 0;
  display: grid;
  gap: 6px;
}
.reward-banner-head {
  display: flex;
  align-items: center;
  flex-wrap: wrap;
  gap: 8px;
}
.reward-banner-badge {
  font-size: 11px;
  font-weight: 600;
  padding: 2px 8px;
  border-radius: 999px;
  background: color-mix(in srgb, #b57f24 16%, transparent);
  color: color-mix(in srgb, #9d6a14 82%, var(--ink));
}
.reward-banner-title {
  font-size: 13px;
  line-height: 1.4;
  color: var(--ink);
}
.reward-banner-progress {
  display: flex;
  align-items: center;
  gap: 10px;
}
.reward-bar-track {
  flex: 1 1 100px;
  height: 6px;
  border-radius: 999px;
  background: color-mix(in srgb, #b57f24 14%, var(--surface));
  overflow: hidden;
}
.reward-bar-fill {
  height: 100%;
  border-radius: 999px;
  background: #c58a24;
  transition: width 0.2s ease;
}
.reward-bar-label {
  font-size: 11px;
  color: var(--muted);
  white-space: nowrap;
  font-variant-numeric: tabular-nums;
}
.reward-banner-actions {
  display: inline-flex;
  align-items: center;
  gap: 8px;
  flex: none;
}
.reward-redeem-btn {
  padding: 6px 13px;
  border-radius: 999px;
  border: 1px solid #b57f24;
  background: #b57f24;
  color: #fff;
  font: inherit;
  font-size: 12px;
  font-weight: 600;
  cursor: pointer;
  transition: transform 0.12s ease, opacity 0.15s ease;
}
.reward-redeem-btn:hover:not(:disabled) {
  transform: translateY(-1px);
}
.reward-redeem-btn:disabled {
  opacity: 0.55;
  cursor: not-allowed;
}
.reward-edit-btn {
  font-size: 12px;
}
</style>
