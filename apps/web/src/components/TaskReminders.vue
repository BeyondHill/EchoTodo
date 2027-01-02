<script setup lang="ts">
import { computed, ref } from 'vue';
import { useWorkspace } from '../state/useWorkspace.ts';
import { usePomodoro } from '../state/usePomodoro.ts';
import { dueReminders, localTime, respondToReminder } from '../domain/planner.ts';
import type { Task } from '../domain/model.ts';
import { useWorkspaceI18n } from '../i18n/workspace.ts';
defineEmits<{edit:[task:Task]}>();
const store=useWorkspace();
const clock=usePomodoro();
const { tx } = useWorkspaceI18n();
const waiting=ref(false);
const scheduled=computed(()=>store.state.tasks.filter(t=>!!t.reminderAt && t.status!=='done'));
const due=computed(()=>dueReminders(scheduled.value,clock.now));
const task=computed(()=>due.value[0]);
async function respond(snooze:boolean) {
  const shown=task.value;
  if(!shown || waiting.value || store.saving) return;
  waiting.value=true;
  try {
    await store.mutate(state=>respondToReminder(state,shown,snooze?Date.now()+600000:null));
  } catch {
    // The workspace error banner provides retry. Keep the original reminder visible.
  } finally {waiting.value=false;}
}
</script>

<template>
  <aside v-if="task" class="task-reminder" role="status">
    <button class="reminder-detail" @click="$emit('edit',task)">
      <small>{{ tx('任务提醒', 'Reminder', 'リマインダー', '할 일 알림') }} · {{localTime(task.reminderAt!).replace('T',' ')}} {{due.length>1?tx(` · 另有 ${due.length-1} 件`, ` · +${due.length-1} more`, ` · 他 ${due.length-1} 件`, ` · 외 ${due.length-1}건`):''}}</small>
      <strong>{{task.title}}</strong>
    </button>
    <button class="text-button" :disabled="waiting || store.saving" @click="respond(true)">{{ tx('10 分钟后', 'Snooze 10m', '10分後に再通知', '10분 뒤') }}</button>
    <button class="button secondary" :disabled="waiting || store.saving" @click="respond(false)">{{ tx('知道了', 'Got it', '確認', '확인') }}</button>
  </aside>
</template>
