<script setup lang="ts">
import { computed, ref } from 'vue';
import type { Reward } from '../domain/model.ts';
import { redeemReward, rewardProgress } from '../domain/rewards.ts';
import { localDate } from '../domain/views.ts';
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
const note = ref(props.reward.note);
const formError = ref('');
const progress = computed(() => rewardProgress(store.state, props.reward));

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
    formError.value = e instanceof Error ? e.message : '兑现失败，请稍后重试';
  }
}
</script>

<template>
  <div class="dialog-backdrop" @click.self="close">
    <div class="surface redeem-dialog" role="dialog" aria-modal="true" aria-label="兑现心愿奖励">
      <header class="redeem-head">
        <div>
          <p class="eyebrow">念念不忘，必有回响</p>
          <h2>✨ 兑现这份心愿</h2>
        </div>
        <button type="button" class="plain-icon" aria-label="关闭" @click="close">
          <UiIcon name="close" />
        </button>
      </header>

      <div class="redeem-summary">
        <strong>{{ reward.title }}</strong>
        <p class="muted">
          来自「{{ progress.targetName }}」 · {{ progress.label }}
        </p>
      </div>

      <form class="redeem-form" @submit.prevent="confirmRedeem">
        <label class="field">
          <span>留一句兑现感言（可选，会收入回响纪念册）</span>
          <textarea
            v-model="note"
            rows="3"
            maxlength="500"
            placeholder="记录一下此刻的心情，或者怎么犒劳自己的"
            :disabled="store.saving"
          ></textarea>
        </label>

        <p class="muted redeem-tip">兑现后不可撤销，这份心愿将作为「心愿回响」永久保存在回响纪念册里。</p>
        <p v-if="formError" class="form-error" role="alert">{{ formError }}</p>

        <div class="redeem-actions">
          <button type="button" class="button secondary" :disabled="store.saving" @click="close">
            稍后再兑
          </button>
          <button type="submit" class="button redeem-submit" :disabled="store.saving">
            {{ store.saving ? '兑现中…' : '✨ 确认兑现' }}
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
