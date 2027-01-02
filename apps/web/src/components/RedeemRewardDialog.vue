<script setup lang="ts">
import { computed, ref } from 'vue';
import type { Reward } from '../domain/model.ts';
import { redeemReward } from '../domain/rewards.ts';
import { localDate } from '../domain/views.ts';
import { useWorkspaceI18n } from '../i18n/workspace.ts';
import { useWorkspace } from '../state/useWorkspace.ts';
import UiIcon from './UiIcon.vue';

const props = defineProps<{
  reward: Reward;
}>();

const emit = defineEmits<{
  close: [];
  redeemed: [];
}>();

const store = useWorkspace();
const { tx, fmtRewardProgress } = useWorkspaceI18n();
const note = ref(props.reward.note);
const formError = ref('');
const progress = computed(() => fmtRewardProgress(store.state, props.reward));

function close() {
  if (store.saving) return;
  emit('close');
}

async function confirmRedeem() {
  if (store.saving) return;
  formError.value = '';
  try {
    const today = localDate();
    await store.mutate((state) => redeemReward(state, props.reward.id, today, note.value));
    emit('redeemed');
  } catch (e) {
    formError.value = e instanceof Error ? e.message : tx('兑现失败，请稍后重试', 'Failed to redeem reward. Please try again.', '交換に失敗しました。しばらくしてから再試行してください', '보상 교환에 실패했습니다. 잠시 후 다시 시도해 주세요');
  }
}
</script>

<template>
  <div class="dialog-backdrop" @click.self="close">
    <div class="surface redeem-dialog" role="dialog" aria-modal="true" :aria-label="tx('兑现心愿奖励', 'Redeem Wish Reward', 'ご褒美を交換', '소원 보상 교환')">
      <header class="redeem-head">
        <div>
          <p class="eyebrow">{{ tx('念念不忘，必有回响', 'EVERY ACTION LEAVES AN ECHO', '日々の歩みに、やさしい響きを', '작은 실천마다 따뜻한 울림이') }}</p>
          <h2>{{ tx('✨ 兑现这份心愿', '✨ Redeem This Wish Reward', '✨ このご褒美を交換する', '✨ 이 소원 보상 교환하기') }}</h2>
        </div>
        <button type="button" class="plain-icon" :aria-label="tx('关闭', 'Close', '閉じる', '닫기')" @click="close">
          <UiIcon name="close" />
        </button>
      </header>

      <div class="redeem-summary">
        <strong>{{ reward.title }}</strong>
        <p class="muted">
          {{ tx(`来自「${progress.targetName}」 · ${progress.label}`, `From “${progress.targetName}” · ${progress.label}`, `「${progress.targetName}」より · ${progress.label}`, `「${progress.targetName}」 · ${progress.label}`) }}
        </p>
      </div>

      <form class="redeem-form" @submit.prevent="confirmRedeem">
        <label class="field">
          <span>{{ tx('留一句兑现感言（可选，会收入回响纪念册）', 'Leave a reflection note (optional, saved to Echo Milestones)', 'ひとこと感想を残す（任意・響きの記念帳に保存されます）', '교환 소감 한 줄 남기기 (선택 · 울림 기념첩에 기록됩니다)') }}</span>
          <textarea
            v-model="note"
            rows="3"
            maxlength="500"
            :placeholder="tx('记录一下此刻的心情，或者怎么犒劳自己的', 'Jot down how it feels or how you treated yourself…', '今の気持ちや、自分へのご褒美の思い出を書き留めましょう', '지금 기분이나 나에게 어떤 선물을 주었는지 적어 보세요')"
            :disabled="store.saving"
          ></textarea>
        </label>

        <p class="muted redeem-tip">{{ tx('兑现后不可撤销，这份心愿将作为「心愿回响」永久保存在回响纪念册里。', 'Redeeming is permanent — this wish will be preserved forever in your Echo Milestones.', '交換後は取り消せません。「ご褒美の響き」として記念帳に永久保存されます。', '교환 후에는 되돌릴 수 없으며, 「소원의 울림」으로 울림 기념첩에 영구 보관됩니다.') }}</p>
        <p v-if="formError" class="form-error" role="alert">{{ formError }}</p>

        <div class="redeem-actions">
          <button type="button" class="button secondary" :disabled="store.saving" @click="close">
            {{ tx('稍后再兑', 'Redeem Later', 'あとにする', '나중에 교환') }}
          </button>
          <button type="submit" class="button redeem-submit" :disabled="store.saving">
            {{ store.saving ? tx('兑现中…', 'Redeeming…', '交換中…', '교환 중…') : tx('✨ 确认兑现', '✨ Confirm & Redeem', '✨ 交換を確定', '✨ 교환 확정') }}
          </button>
        </div>
      </form>
    </div>
  </div>
</template>

<style scoped>
.dialog-backdrop {
  position: fixed;
  inset: 0;
  background: rgba(20, 32, 48, 0.34);
  display: flex;
  align-items: center;
  justify-content: center;
  padding: 20px;
  z-index: 75;
}
.redeem-dialog {
  width: min(460px, 100%);
  max-height: 90vh;
  overflow: auto;
  padding: 22px 24px;
}
.redeem-head {
  display: flex;
  align-items: flex-start;
  justify-content: space-between;
  margin-bottom: 14px;
}
.redeem-head h2 {
  margin: 4px 0 0;
  font-family: var(--font-journal);
  font-size: 21px;
}
.redeem-summary {
  padding: 14px 16px;
  border-radius: 12px;
  border: 1px solid color-mix(in srgb, #b57f24 38%, var(--line));
  background: color-mix(in srgb, #f5c96b 16%, var(--page));
  margin-bottom: 14px;
}
.redeem-summary strong {
  display: block;
  font-size: 16px;
  margin-bottom: 4px;
}
.redeem-summary p {
  margin: 0;
  font-size: 12px;
}
.redeem-form {
  display: grid;
  gap: 12px;
}
.redeem-tip {
  margin: 0;
  font-size: 12px;
}
.redeem-actions {
  display: flex;
  justify-content: flex-end;
  gap: 10px;
  margin-top: 6px;
}
.redeem-submit {
  background: #b57f24;
  border-color: #b57f24;
}
</style>
