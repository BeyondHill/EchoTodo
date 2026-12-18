<script setup lang="ts">
import { computed, ref, watch } from 'vue';
import type { Reward, RewardTargetKind } from '../domain/model.ts';
import {
  REWARD_PRESET_DAYS,
  createReward,
  deleteReward,
  upsertReward,
} from '../domain/rewards.ts';
import { useWorkspace } from '../state/useWorkspace.ts';
import UiIcon from './UiIcon.vue';

const props = defineProps<{
  reward?: Reward | null;
  defaultTargetKind?: RewardTargetKind;
  defaultTargetId?: string | null;
}>();

const emit = defineEmits<{
  close: [];
  saved: [];
}>();

const store = useWorkspace();
const habits = computed(() => store.state.habits ?? []);
const projects = computed(() =>
  store.state.projects.filter((p) => p.status !== 'archived' || p.id === props.reward?.targetId),
);

const isEditing = computed(() => !!props.reward);
const isRedeemed = computed(() => props.reward?.status === 'redeemed');

const targetKind = ref<RewardTargetKind>('habit');
const targetId = ref<string>('');
const targetDays = ref<number>(7);
const title = ref('');
const note = ref('');
const formError = ref('');

function initDraft() {
  formError.value = '';
  if (props.reward) {
    targetKind.value = props.reward.targetKind;
    targetId.value = props.reward.targetId ?? '';
    targetDays.value = props.reward.targetDays ?? 7;
    title.value = props.reward.title;
    note.value = props.reward.note;
    return;
  }
  const preferredKind: RewardTargetKind =
    props.defaultTargetKind ??
    (habits.value.length > 0 ? 'habit' : projects.value.length > 0 ? 'project' : 'habit');
  targetKind.value = preferredKind;
  if (preferredKind === 'habit') {
    targetId.value =
      props.defaultTargetId && habits.value.some((h) => h.id === props.defaultTargetId)
        ? props.defaultTargetId
        : (habits.value[0]?.id ?? '');
  } else {
    targetId.value =
      props.defaultTargetId && projects.value.some((p) => p.id === props.defaultTargetId)
        ? props.defaultTargetId
        : (projects.value[0]?.id ?? '');
  }
  targetDays.value = 7;
  title.value = '';
  note.value = '';
}

initDraft();

watch(targetKind, (kind) => {
  if (isEditing.value) return;
  if (kind === 'habit') {
    if (!habits.value.some((h) => h.id === targetId.value)) {
      targetId.value = habits.value[0]?.id ?? '';
    }
  } else {
    if (!projects.value.some((p) => p.id === targetId.value)) {
      targetId.value = projects.value[0]?.id ?? '';
    }
  }
});

const hasAvailableTarget = computed(() =>
  targetKind.value === 'habit' ? habits.value.length > 0 : projects.value.length > 0,
);

function close() {
  if (store.saving) return;
  emit('close');
}

async function submit() {
  if (store.saving || isRedeemed.value) return;
  formError.value = '';
  try {
    const parsedDays = targetKind.value === 'habit' ? Math.trunc(Number(targetDays.value)) : null;
    const base = props.reward;
    const reward: Reward = base
      ? {
          ...base,
          title: title.value,
          note: note.value,
          targetKind: targetKind.value,
          targetId: targetId.value || null,
          targetDays: parsedDays,
        }
      : createReward({
          title: title.value,
          note: note.value,
          targetKind: targetKind.value,
          targetId: targetId.value || null,
          targetDays: parsedDays,
        });
    await store.mutate((state) => upsertReward(state, reward));
    emit('saved');
  } catch (e) {
    formError.value = e instanceof Error ? e.message : '保存失败，请稍后重试';
  }
}

async function remove() {
  if (!props.reward || store.saving) return;
  if (!window.confirm(`确认删除心愿奖励「${props.reward.title}」？`)) return;
  try {
    const id = props.reward.id;
    await store.mutate((state) => deleteReward(state, id));
    emit('saved');
  } catch (e) {
    formError.value = e instanceof Error ? e.message : '删除失败，请稍后重试';
  }
}
</script>

<template>
  <div class="dialog-backdrop" @click.self="close">
    <div
      class="surface reward-dialog"
      role="dialog"
      aria-modal="true"
      :aria-label="isEditing ? '编辑心愿奖励' : '设定心愿奖励'"
    >
      <header class="reward-dialog-head">
        <div>
          <p class="eyebrow">念念不忘，必有回响</p>
          <h2>{{ isEditing ? '编辑心愿奖励' : '设定心愿奖励' }}</h2>
        </div>
        <button type="button" class="plain-icon" aria-label="关闭" @click="close">
          <UiIcon name="close" />
        </button>
      </header>

      <form class="reward-form" @submit.prevent="submit">
        <div class="field">
          <span>关联目标类型</span>
          <div class="switch-row" role="group" aria-label="目标类型">
            <button
              type="button"
              :aria-pressed="targetKind === 'habit'"
              :disabled="store.saving || isEditing"
              @click="targetKind = 'habit'"
            >
              习惯打卡
            </button>
            <button
              type="button"
              :aria-pressed="targetKind === 'project'"
              :disabled="store.saving || isEditing"
              @click="targetKind = 'project'"
            >
              项目完成
            </button>
          </div>
        </div>

        <label class="field">
          <span>{{ targetKind === 'habit' ? '选择习惯' : '选择项目' }}</span>
          <select
            v-if="hasAvailableTarget"
            v-model="targetId"
            :disabled="store.saving || isEditing"
            required
          >
            <template v-if="targetKind === 'habit'">
              <option v-for="h in habits" :key="h.id" :value="h.id">
                {{ h.title }}（已打卡 {{ h.checkins.length }} 天）
              </option>
            </template>
            <template v-else>
              <option v-for="p in projects" :key="p.id" :value="p.id">
                {{ p.title }}
              </option>
            </template>
          </select>
          <p v-else class="muted empty-target-hint">
            {{
              targetKind === 'habit'
                ? '还没有习惯，请先新建一个习惯再设定阶段奖励。'
                : '还没有可用项目，请先新建一个项目再设定完工奖励。'
            }}
          </p>
        </label>

        <div v-if="targetKind === 'habit'" class="field">
          <span>达成条件（累计打卡天数）</span>
          <div class="preset-days">
            <button
              v-for="days in REWARD_PRESET_DAYS"
              :key="days"
              type="button"
              class="preset-chip"
              :class="{ selected: targetDays === days }"
              :disabled="store.saving || isRedeemed"
              @click="targetDays = days"
            >
              {{ days }} 天
            </button>
          </div>
          <div class="custom-days-row">
            <input
              v-model.number="targetDays"
              type="number"
              min="1"
              max="3650"
              step="1"
              :disabled="store.saving || isRedeemed"
              aria-label="自定义累计打卡天数"
            />
            <span class="muted">天（支持给同一习惯设多个阶段奖励）</span>
          </div>
        </div>

        <label class="field">
          <span>达成后奖励自己什么？</span>
          <input
            v-model="title"
            type="text"
            maxlength="100"
            placeholder="例如：买一本想看很久的书、周末去吃顿大餐"
            :disabled="store.saving || isRedeemed"
            required
          />
        </label>

        <label class="field">
          <span>备注 / 心愿说明（可选）</span>
          <textarea
            v-model="note"
            rows="2"
            maxlength="500"
            placeholder="写一点细节或给达成时的自己留句话"
            :disabled="store.saving || isRedeemed"
          ></textarea>
        </label>

        <p v-if="formError" class="form-error" role="alert">{{ formError }}</p>

        <div class="reward-dialog-actions">
          <button
            v-if="isEditing"
            type="button"
            class="text-button danger-text"
            :disabled="store.saving"
            @click="remove"
          >
            删除奖励
          </button>
          <div class="reward-dialog-right">
            <button type="button" class="button secondary" :disabled="store.saving" @click="close">
              取消
            </button>
            <button
              v-if="!isRedeemed"
              type="submit"
              class="button"
              :disabled="store.saving || !hasAvailableTarget"
            >
              {{ store.saving ? '保存中…' : '保存心愿' }}
            </button>
          </div>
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
  z-index: 70;
}
.reward-dialog {
  width: min(490px, 100%);
  max-height: 90vh;
  overflow: auto;
  padding: 22px 24px;
}
.reward-dialog-head {
  display: flex;
  align-items: flex-start;
  justify-content: space-between;
  margin-bottom: 16px;
}
.reward-dialog-head h2 {
  margin: 4px 0 0;
  font-family: var(--font-journal);
  font-size: 21px;
}
.reward-form {
  display: grid;
  gap: 14px;
}
.empty-target-hint {
  margin: 4px 0 0;
  font-size: 12px;
}
.preset-days {
  display: flex;
  flex-wrap: wrap;
  gap: 8px;
}
.preset-chip {
  padding: 5px 11px;
  border-radius: 999px;
  border: 1px solid var(--line);
  background: var(--page);
  color: var(--ink);
  font: inherit;
  font-size: 12px;
  cursor: pointer;
}
.preset-chip.selected {
  border-color: #b57f24;
  background: color-mix(in srgb, #f5c96b 20%, var(--page));
  color: color-mix(in srgb, #9d6a14 85%, var(--ink));
  font-weight: 600;
}
.custom-days-row {
  display: flex;
  align-items: center;
  gap: 10px;
  margin-top: 8px;
}
.custom-days-row input {
  width: 110px;
}
.custom-days-row span {
  font-size: 12px;
}
.reward-dialog-actions {
  display: flex;
  align-items: center;
  justify-content: space-between;
  gap: 12px;
  margin-top: 6px;
}
.reward-dialog-right {
  display: inline-flex;
  gap: 10px;
  margin-left: auto;
}
.danger-text {
  color: var(--danger, #b84239);
}
</style>
