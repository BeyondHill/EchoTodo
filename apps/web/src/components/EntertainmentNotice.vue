<script setup lang="ts">
import { computed, ref, watch } from 'vue';
import { Button, Dialog } from 'tdesign-vue-next';
import { useWorkspaceI18n } from '../i18n/workspace.ts';
import { usePomodoro } from '../state/usePomodoro.ts';
const focus=usePomodoro();
const { tx } = useWorkspaceI18n();
const visible=ref(false);
const active=computed(()=>focus.state.session?.taskCategory==='entertainment' && focus.state.session.status==='running');
const confirmationKey=computed(()=>active.value && focus.needsEntertainmentConfirmation?`${focus.state.session?.id}:${focus.today}`:'');
watch(confirmationKey,key=>{visible.value=!!key;},{immediate:true});
watch(()=>focus.budgetConfirmationRequested,requested=>{
  if(requested){visible.value=true;focus.budgetConfirmationRequested=false;}
});
async function confirm() {
  try{await focus.acknowledgeEntertainment();visible.value=false;}
  catch{/* The global timer error retains the failed persistence message. */}
}
async function pause() {
  try{await focus.pause();visible.value=false;}
  catch{/* Keep visible errors and do not report unsaved confirmation. */}
}
</script>
<template>
  <section v-if="active && focus.entertainment.level!=='normal'" class="entertainment-notice" role="status" :aria-label="tx('娱乐预算提醒', 'Leisure budget reminder', '娯楽時間目安のお知らせ', '여가 예산 알림')">
    <span>{{focus.entertainment.level==='near'?tx('娱乐时间已接近今日预算，记得给自己留个收尾。', 'Approaching today’s leisure budget — leave a gentle moment to wrap up.', '今日の娯楽時間目安に近づいています。そろそろ区切りの準備をしましょう。', '오늘의 여가 예산에 가까워졌습니다. 여유 있게 마무리를 준비해 보세요.'):tx('已经达到今日娱乐预算。可以继续，也可以暂歇一下。', 'Today’s leisure budget reached. Continue if you choose, or take a calm pause.', '今日の娯楽時間目安に達しました。続けることも、ひと休みすることもできます。', '오늘 여가 시간 예산에 도달했습니다. 계속하거나 잠시 쉬어가도 좋습니다.')}}</span>
    <Button v-if="focus.needsEntertainmentConfirmation" size="small" variant="outline" :disabled="focus.saving || focus.loading" @click="visible=true">{{ tx('确认继续', 'Confirm & Continue', '確認して続ける', '확인 후 계속') }}</Button>
    <RouterLink to="/focus" class="text-button">{{ tx('查看计时 →', 'View Timer →', 'タイマーを見る →', '타이머 보기 →') }}</RouterLink>
  </section>
  <Dialog v-model:visible="visible" :header="tx('已经达到今天的娱乐预算', 'Today’s Leisure Budget Reached', '今日の娯楽時間目安に達しました', '오늘의 여가 예산에 도달했습니다')" :confirm-btn="{content:tx('我决定继续', 'Continue by Choice', 'このまま続ける', '계속 진행하기'),loading:focus.saving,disabled:focus.loading}" :cancel-btn="{content:tx('先暂停计时', 'Pause Timer', 'いったん一時停止', '타이머 일시정지'),disabled:focus.saving || focus.loading}" :close-btn="false" :close-on-esc-keydown="false" :close-on-overlay-click="false" @confirm="confirm" @cancel="pause">
    <p>{{ tx('娱乐也是正常安排。你可以继续，或先停下来歇一会儿。确认只代表今天主动选择继续，不会阻止或关闭游戏。', 'Leisure is a healthy part of your day. You may continue or pause for a rest. Confirming simply records your conscious choice — EchoTodo never blocks apps or closes games.', '娯楽も大切な予定のひとつです。このまま続けるか、ひと休みするかを選べます。アプリやゲームを強制終了・制限することはありません。', '여가 역시 소중한 일과입니다. 계속할지 잠시 쉴지 스스로 선택할 수 있으며, 다른 앱이나 게임을 절대 차단하지 않습니다.') }}</p>
    <p class="muted mt-3">{{ tx(`当前任务：${focus.state.session?.taskTitle ?? ''}。等待选择期间仍会计时；暂停后若继续玩，请重新开启计时。`, `Current task: ${focus.state.session?.taskTitle ?? ''}. The timer keeps running while this prompt is open; resume timing whenever you play again.`, `現在のタスク：${focus.state.session?.taskTitle ?? ''}。選択中も計測は続きます。一時停止後に再開する場合はもう一度タイマーを開始してください。`, `현재 항목: ${focus.state.session?.taskTitle ?? ''}. 선택 대기 중에도 시간은 계속 기록되며, 일시정지 후 다시 즐길 때는 타이머를 재개해 주세요.`) }}</p>
  </Dialog>
</template>
