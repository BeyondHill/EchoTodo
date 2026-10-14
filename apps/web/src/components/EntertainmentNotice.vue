<script setup lang="ts">
import { computed, ref, watch } from 'vue';
import { Button, Dialog } from 'tdesign-vue-next';
import { usePomodoro } from '../state/usePomodoro.ts';
const focus=usePomodoro();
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
  <section v-if="active && focus.entertainment.level!=='normal'" class="entertainment-notice" role="status" aria-label="娱乐预算提醒">
    <span>{{focus.entertainment.level==='near'?'娱乐时间已接近今日预算，记得给自己留个收尾。':'已经达到今日娱乐预算。可以继续，也可以暂歇一下。'}}</span>
    <Button v-if="focus.needsEntertainmentConfirmation" size="small" variant="outline" :disabled="focus.saving || focus.loading" @click="visible=true">确认继续</Button>
    <RouterLink to="/focus" class="text-button">查看计时 →</RouterLink>
  </section>
  <Dialog v-model:visible="visible" header="已经达到今天的娱乐预算" :confirm-btn="{content:'我决定继续',loading:focus.saving,disabled:focus.loading}" :cancel-btn="{content:'先暂停计时',disabled:focus.saving || focus.loading}" :close-btn="false" :close-on-esc-keydown="false" :close-on-overlay-click="false" @confirm="confirm" @cancel="pause">
    <p>娱乐也是正常安排。你可以继续，或先停下来歇一会儿。确认只代表今天主动选择继续，不会阻止或关闭游戏。</p>
    <p class="muted mt-3">当前任务：{{focus.state.session?.taskTitle}}。等待选择期间仍会计时；暂停后若继续玩，请重新开启计时。</p>
  </Dialog>
</template>
