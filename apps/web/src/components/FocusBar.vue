<script setup lang="ts">
import { computed, onUnmounted, watch } from 'vue';
import { useRoute } from 'vue-router';
import { Button } from 'tdesign-vue-next';
import { usePomodoro } from '../state/usePomodoro.ts';
import { useWorkspaceI18n } from '../i18n/workspace.ts';

const focus = usePomodoro();
const route = useRoute();
const { tx } = useWorkspaceI18n();
const session = computed(() => focus.state.session);
let preTimerTitle: string | null = null;

watch(
  () => [session.value?.status, focus.timeLabel, session.value?.mode],
  () => {
    if (session.value) {
      if (preTimerTitle === null) preTimerTitle = document.title;
      document.title =
        session.value.status === 'completed'
          ? `${session.value.mode === 'countup' ? tx('已记录', 'Logged', '記録完了', '기록됨') : tx('到时了', 'Time is up', '時間です', '시간 종료')} · EchoTodo`
          : `${focus.timeLabel}${session.value.status === 'paused' ? ' ⏸' : ''} · EchoTodo`;
    } else if (preTimerTitle !== null) {
      document.title = preTimerTitle;
      preTimerTitle = null;
    }
  },
  { immediate: true },
);
onUnmounted(() => {
  if (preTimerTitle !== null) {
    document.title = preTimerTitle;
    preTimerTitle = null;
  }
});
async function action(kind: 'pause' | 'resume' | 'reset') {
  try {
    await focus[kind]();
  } catch {
    /* Visible store error. */
  }
}
</script>

<template>
  <div v-if="focus.error" class="focus-storage-error" role="alert">
    <span>{{ focus.error }}</span>
    <Button size="small" variant="outline" :loading="focus.loading" :disabled="focus.saving" @click="focus.reload">
      {{ tx('重新读取', 'Reload', '再読み込み', '다시 불러오기') }}
    </Button>
  </div>
  <div v-if="session?.status === 'completed'" class="focus-complete-note" role="status">
    <span>
      <strong>{{
        session.mode === 'break'
          ? tx('休息结束了', 'Break finished', '休憩が終わりました', '휴식이 끝났습니다')
          : session.taskCategory === 'entertainment'
            ? tx('娱乐计时已记录', 'Leisure time logged', '娯楽時間を記録しました', '여가 시간이 기록되었습니다')
            : tx('这一轮专注结束了', 'Focus session complete!', '集中ラウンドが完了しました', '이번 집중 세션이 끝났습니다')
      }}</strong>
      <small>{{
        session.mode === 'break'
          ? tx('准备好后，再开始下一轮。', 'Start your next round whenever you feel ready.', '準備ができたら次のラウンドへ。', '준비가 되면 다음 라운드를 시작하세요.')
          : tx('可以歇一会儿。任务是否完成，由你决定。', 'Take a breath — check off the task whenever it feels done.', 'ひと息つきましょう。タスクの完了は自分で決められます。', '잠시 쉬어가세요. 할 일 완료 여부는 직접 선택할 수 있습니다.')
      }}</small>
    </span>
    <RouterLink v-if="route.path !== '/focus'" to="/focus" class="text-button">
      {{ tx('前往番茄钟', 'Open Pomodoro', 'タイマーへ', '뽀모도로 열기') }}
    </RouterLink>
    <Button size="small" variant="text" :disabled="focus.saving || focus.loading" @click="action('reset')">
      {{ tx('知道了', 'Got it', 'OK', '확인') }}
    </Button>
  </div>
  <section v-else-if="session && route.path !== '/focus'" class="focus-mini-bar" :aria-label="tx('当前番茄钟', 'Active Pomodoro', '実行中のタイマー', '현재 뽀모도로')">
    <RouterLink to="/focus" class="focus-mini-link">
      <svg aria-hidden="true" viewBox="0 0 28 28">
        <path d="M14.8 6.4C3.9 4.8.6 20.1 9.3 24.4c8.4 4.2 17.5-3.5 13.5-12.1-1.4-3.4-5-6.8-10.7-5.4" />
        <path d="m10.7 2.3 6.3-.2m-3.2.6.2 3m-.4 5.3.4 5.2 3.7 1.7m3-12.4 2.1 2.2" />
        <path stroke-width="1" d="M8 22.3c3 3.8 11.3 2.5 13.6-2.7" />
      </svg>
      <span class="focus-mini-clock">{{ focus.timeLabel }}</span>
      <span class="focus-mini-copy">
        <strong>{{ session.mode === 'break' ? tx('休息一下', 'Short Break', '小休憩', '짧은 휴식') : session.taskTitle || tx('独立专注', 'Free Focus', '単独集中', '자유 집중') }}</strong>
        <small>{{
          session.status === 'paused'
            ? tx('已暂停', 'Paused', '一時停止中', '일시정지됨')
            : session.mode === 'break'
              ? tx('休息中', 'Resting', '休憩中', '휴식 중')
              : session.taskCategory === 'entertainment'
                ? tx('娱乐计时中', 'Leisure timer', '娯楽タイマー', '여가 타이머')
                : tx('专注中', 'Focusing', '集中中', '집중 중')
        }}</small>
      </span>
    </RouterLink>
    <Button size="small" variant="outline" :disabled="focus.saving || focus.loading" @click="action(session.status === 'running' ? 'pause' : 'resume')">
      {{ session.status === 'running' ? tx('暂停', 'Pause', '一時停止', '일시정지') : tx('继续', 'Resume', '再開', '계속') }}
    </Button>
  </section>
</template>
