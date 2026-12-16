<script setup lang="ts">
import { computed, onUnmounted, watch } from 'vue';
import { useRoute } from 'vue-router';
import { Button } from 'tdesign-vue-next';
import { usePomodoro } from '../state/usePomodoro.ts';
const focus=usePomodoro();
const route=useRoute();
const session=computed(()=>focus.state.session);
const initialTitle=document.title;
watch(()=>[session.value?.status,focus.timeLabel,session.value?.mode],()=>{
  document.title=session.value ? session.value.status==='completed' ? `${session.value.mode==='countup'?'已记录':'到时了'} · 回响` : `${focus.timeLabel}${session.value.status==='paused'?' 已暂停':''} · ${session.value.mode==='break'?'休息':session.value.mode==='countup'?'正计时':'专注'} · 回响` : initialTitle;
},{immediate:true});
onUnmounted(()=>{document.title=initialTitle;});
async function action(kind:'pause'|'resume'|'reset') {try{await focus[kind]();}catch{/* Visible store error. */}}
</script>
<template>
  <div v-if="focus.error" class="focus-storage-error" role="alert"><span>{{focus.error}}</span><Button size="small" variant="outline" :loading="focus.loading" :disabled="focus.saving" @click="focus.reload">重新读取</Button></div>
  <div v-if="session?.status==='completed'" class="focus-complete-note" role="status">
    <span><strong>{{session.mode==='break'?'休息结束了':session.taskCategory==='entertainment'?'娱乐计时已记录':'这一轮专注结束了'}}</strong><small>{{session.mode==='break'?'准备好后，再开始下一轮。':'可以歇一会儿。任务是否完成，由你决定。'}}</small></span>
    <RouterLink v-if="route.path!=='/focus'" to="/focus" class="text-button">前往番茄钟</RouterLink>
    <Button size="small" variant="text" :disabled="focus.saving || focus.loading" @click="action('reset')">知道了</Button>
  </div>
  <section v-else-if="session && route.path!=='/focus'" class="focus-mini-bar" aria-label="当前番茄钟">
    <RouterLink to="/focus" class="focus-mini-link">
      <svg aria-hidden="true" viewBox="0 0 28 28">
        <path d="M14.8 6.4C3.9 4.8.6 20.1 9.3 24.4c8.4 4.2 17.5-3.5 13.5-12.1-1.4-3.4-5-6.8-10.7-5.4"/>
        <path d="m10.7 2.3 6.3-.2m-3.2.6.2 3m-.4 5.3.4 5.2 3.7 1.7m3-12.4 2.1 2.2"/>
        <path stroke-width="1" d="M8 22.3c3 3.8 11.3 2.5 13.6-2.7"/>
      </svg>
      <span class="focus-mini-clock">{{focus.timeLabel}}</span><span class="focus-mini-copy"><strong>{{session.mode==='break'?'休息一下':session.taskTitle || '独立专注'}}</strong><small>{{session.status==='paused'?'已暂停':session.mode==='break'?'休息中':session.taskCategory==='entertainment'?'娱乐计时中':'专注中'}}</small></span>
    </RouterLink>
    <Button size="small" variant="outline" :disabled="focus.saving || focus.loading" @click="action(session.status==='running'?'pause':'resume')">{{session.status==='running'?'暂停':'继续'}}</Button>
  </section>
</template>
