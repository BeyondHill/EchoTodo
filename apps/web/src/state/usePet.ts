import { defineStore } from 'pinia';
import { ref, shallowRef } from 'vue';
import type { PetFeedback, PetState } from '../domain/pet.ts';

const preferenceKey='taskloom.pet.preferences.v1';
export const usePet=defineStore('pet',()=>{
  const hidden=ref(false);
  const error=ref('');
  const feedback=shallowRef<PetFeedback|null>(null);
  const eventId=ref(0);
  let timer:ReturnType<typeof setTimeout>|undefined;
  function clearFeedback(){clearTimeout(timer);timer=undefined;feedback.value=null;}
  function show(state:PetState){
    const active=feedback.value;
    if(active && active.expiresAt>Date.now() && (active.state==='happy' || active.state==='celebrate') && state!=='happy' && state!=='celebrate')return;
    clearFeedback();eventId.value++;
    feedback.value={state,expiresAt:Date.now()+4000};
    timer=setTimeout(clearFeedback,4000);
  }
  function setHidden(value:boolean){
    try{localStorage.setItem(preferenceKey,JSON.stringify({version:1,hidden:value}));hidden.value=value;error.value='';return true;}
    catch{error.value='宠物显示设置未保存，请检查浏览器存储权限后重试。';return false;}
  }
  function loadPreferences(){
    try{
      const raw=localStorage.getItem(preferenceKey);
      if(raw===null){hidden.value=false;error.value='';return;}
      const value=JSON.parse(raw);
      if(value?.version!==1 || typeof value.hidden!=='boolean')throw new Error('invalid preference');
      hidden.value=value.hidden;error.value='';
    }catch{error.value='无法读取宠物显示设置，暂用当前设置；原记录未覆盖。';}
  }
  function startRuntime(){
    loadPreferences();
    const sync=(event:StorageEvent)=>{if(event.key===preferenceKey || event.key===null)loadPreferences();};
    if(typeof window!=='undefined')window.addEventListener('storage',sync);
    return ()=>{clearFeedback();if(typeof window!=='undefined')window.removeEventListener('storage',sync);};
  }
  return {hidden,error,feedback,eventId,show,setHidden,startRuntime};
});
