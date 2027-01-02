<script setup lang="ts">
import { computed, ref, watch } from 'vue';
import type { Reward, RewardTargetKind } from '../domain/model.ts';
import {
  REWARD_PRESET_DAYS,
  createReward,
  deleteReward,
  upsertReward,
} from '../domain/rewards.ts';
import { useWorkspaceI18n } from '../i18n/workspace.ts';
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
const { tx } = useWorkspaceI18n();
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
    formError.value = e instanceof Error ? e.message : tx('保存失败，请稍后重试', 'Failed to save. Please try again.', '保存に失敗しました。再試行してください', '저장에 실패했습니다. 잠시 후 다시 시도해 주세요');
  }
}

async function remove() {
  if (!props.reward || store.saving) return;
  if (!window.confirm(tx(`确认删除心愿奖励「${props.reward.title}」？`, `Delete wish reward “${props.reward.title}”?`, `ご褒美「${props.reward.title}」を削除しますか？`, `소원 보상 「${props.reward.title}」을(를) 삭제할까요?`))) return;
  try {
    const id = props.reward.id;
    await store.mutate((state) => deleteReward(state, id));
    emit('saved');
  } catch (e) {
    formError.value = e instanceof Error ? e.message : tx('删除失败，请稍后重试', 'Failed to delete. Please try again.', '削除に失敗しました。再試行してください', '삭제에 실패했습니다. 다시 시도해 주세요');
  }
}
</script>

<template>
  <div class="dialog-backdrop" @click.self="close">
    <div
      class="surface reward-dialog"
      role="dialog"
      aria-modal="true"
      :aria-label="isEditing ? tx('编辑心愿奖励', 'Edit Wish Reward', 'ご褒美を編集', '소원 보상 편집') : tx('设定心愿奖励', 'Set Wish Reward', 'ご褒美を設定', '소원 보상 설정')"
    >
      <header class="reward-dialog-head">
        <div>
          <p class="eyebrow">{{ tx('念念不忘，必有回响', 'EVERY ACTION LEAVES AN ECHO', '日々の歩みに、やさしい響きを', '작은 실천마다 따뜻한 울림이') }}</p>
          <h2>{{ isEditing ? tx('编辑心愿奖励', 'Edit Wish Reward', 'ご褒美を編集', '소원 보상 편집') : tx('设定心愿奖励', 'Set Wish Reward', 'ご褒美を設定', '소원 보상 설정') }}</h2>
        </div>
        <button type="button" class="plain-icon" :aria-label="tx('关闭', 'Close', '閉じる', '닫기')" @click="close">
          <UiIcon name="close" />
        </button>
      </header>

      <form class="reward-form" @submit.prevent="submit">
        <div class="field">
          <span>{{ tx('关联目标类型', 'Linked Goal Type', '対象の種類', '연결 목표 유형') }}</span>
          <div class="switch-row" role="group" :aria-label="tx('目标类型', 'Goal type', '対象タイプ', '목표 유형')">
            <button
              type="button"
              :aria-pressed="targetKind === 'habit'"
              :disabled="store.saving || isEditing"
              @click="targetKind = 'habit'"
            >
              {{ tx('习惯打卡', 'Habit Check-ins', '習慣チェック', '습관 인증') }}
            </button>
            <button
              type="button"
              :aria-pressed="targetKind === 'project'"
              :disabled="store.saving || isEditing"
              @click="targetKind = 'project'"
            >
              {{ tx('项目完成', 'Project Completion', 'プロジェクト完了', '프로젝트 완료') }}
            </button>
          </div>
        </div>

        <label class="field">
          <span>{{ targetKind === 'habit' ? tx('选择习惯', 'Choose Habit', '習慣を選択', '습관 선택') : tx('选择项目', 'Choose Project', 'プロジェクトを選択', '프로젝트 선택') }}</span>
          <select
            v-if="hasAvailableTarget"
            v-model="targetId"
            :disabled="store.saving || isEditing"
            required
          >
            <template v-if="targetKind === 'habit'">
              <option v-for="h in habits" :key="h.id" :value="h.id">
                {{ tx(`${h.title}（已打卡 ${h.checkins.length} 天）`, `${h.title} (${h.checkins.length}d checked in)`, `${h.title}（累計 ${h.checkins.length} 日）`, `${h.title} (누적 ${h.checkins.length}일)`) }}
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
                ? tx('还没有习惯，请先新建一个习惯再设定阶段奖励。', 'No habits yet — create a habit first before setting a milestone reward.', 'まだ習慣がありません。先に習慣を作成してからご褒美を設定してください。', '아직 습관이 없습니다. 먼저 습관을 만든 뒤 단계 보상을 설정해 주세요.')
                : tx('还没有可用项目，请先新建一个项目再设定完工奖励。', 'No active projects yet — create a project first before setting a completion reward.', '利用可能なプロジェクトがありません。先にプロジェクトを作成してください。', '사용 가능한 프로젝트가 없습니다. 먼저 프로젝트를 만든 뒤 완료 보상을 설정해 주세요.')
            }}
          </p>
        </label>

        <div v-if="targetKind === 'habit'" class="field">
          <span>{{ tx('达成条件（累计打卡天数）', 'Milestone Condition (Cumulative Days)', '達成条件（累計達成日数）', '달성 조건 (누적 인증 일수)') }}</span>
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
              {{ tx(`${days} 天`, `${days}d`, `${days}日`, `${days}일`) }}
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
              :aria-label="tx('自定义累计打卡天数', 'Custom cumulative check-in days', 'カスタム累計日数', '사용자 지정 누적 일수')"
            />
            <span class="muted">{{ tx('天（支持给同一习惯设多个阶段奖励）', 'days (multiple tiered rewards per habit supported)', '日（同じ習慣に複数段階のご褒美を設定できます）', '일 (한 습관에 여러 단계 보상을 설정할 수 있습니다)') }}</span>
          </div>
        </div>

        <label class="field">
          <span>{{ tx('达成后奖励自己什么？', 'How will you reward yourself?', '達成したら自分に何を贈りますか？', '달성하면 나에게 어떤 선물을 줄까요?') }}</span>
          <input
            v-model="title"
            type="text"
            maxlength="100"
            :placeholder="tx('例如：买一本想看很久的书、周末去吃顿大餐', 'e.g., Buy a book on my wishlist, weekend brunch treat', '例：読みたかった本を買う、週末に美味しい食事へ行く', '예: 읽고 싶었던 책 사기, 주말에 맛있는 식사하기')"
            :disabled="store.saving || isRedeemed"
            required
          />
        </label>

        <label class="field">
          <span>{{ tx('备注 / 心愿说明（可选）', 'Notes (optional)', 'メモ・ひとこと（任意）', '메모 / 소원 설명 (선택)') }}</span>
          <textarea
            v-model="note"
            rows="2"
            maxlength="500"
            :placeholder="tx('写一点细节或给达成时的自己留句话', 'Leave a little note for your future self…', '達成した日の自分へひとこと残しましょう', '달성한 날의 나에게 남길 한마디를 적어 보세요')"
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
            {{ tx('删除奖励', 'Delete Reward', 'ご褒美を削除', '보상 삭제') }}
          </button>
          <div class="reward-dialog-right">
            <button type="button" class="button secondary" :disabled="store.saving" @click="close">
              {{ tx('取消', 'Cancel', 'キャンセル', '취소') }}
            </button>
            <button
              v-if="!isRedeemed"
              type="submit"
              class="button"
              :disabled="store.saving || !hasAvailableTarget"
            >
              {{ store.saving ? tx('保存中…', 'Saving…', '保存中…', '저장 중…') : tx('保存心愿', 'Save Wish', 'ご褒美を保存', '소원 저장') }}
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
