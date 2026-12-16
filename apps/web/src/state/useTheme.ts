import { computed, ref, watchEffect } from 'vue';
import { themeFor } from '../domain/navigation.ts';
import type { ThemeMode } from '../domain/navigation.ts';

const key='taskloom-appearance';
const sceneKey='taskloom-scene';
type Scene='sketch'|'coast';
const media=matchMedia('(prefers-color-scheme: dark)');
const systemDark=ref(media.matches);
const mode=ref<ThemeMode>('system');
const resolved=computed(()=>themeFor(mode.value,systemDark.value));
const defaultScene:Scene='coast';
const preferredScene=ref<Scene>(defaultScene);
const preview=ref<Scene|null>(null);
const previewing=computed(()=>preview.value!==null);
const scene=computed(()=>preview.value ?? preferredScene.value);
const modeTemporary=ref(false);
const sceneTemporary=ref(false);
const temporary=computed(()=>modeTemporary.value || sceneTemporary.value);

function readPreview() {
  const value=new URLSearchParams(window.location.search).get('scene');
  preview.value=value==='coast'||value==='sketch'?value:null;
}

function readScene(value:string|null) {
  preferredScene.value=value==='sketch'||value==='coast'?value:defaultScene;
}

function readMode(value:string|null) {
  mode.value=value==='dark'||value==='light'?value:'system';
}

export function useTheme() {
  function choose(value:ThemeMode) {
    mode.value=value;
    try {localStorage.setItem(key,value); modeTemporary.value=false;}
    catch {modeTemporary.value=true;}
  }
  function chooseScene(value:Scene) {
    preferredScene.value=value;
    preview.value=null;
    const url=new URL(window.location.href);
    if(url.searchParams.has('scene')) {
      url.searchParams.delete('scene');
      window.history.replaceState(window.history.state,'',url);
    }
    try {localStorage.setItem(sceneKey,value); sceneTemporary.value=false;}
    catch {sceneTemporary.value=true;}
  }
  return {mode,resolved,choose,temporary,scene,chooseScene,previewing};
}

export function startTheme() {
  readPreview();
  try {readMode(localStorage.getItem(key));} catch {modeTemporary.value=true;}
  try {readScene(localStorage.getItem(sceneKey));} catch {sceneTemporary.value=true;}
  const onSystem=()=>systemDark.value=media.matches;
  const onStorage=(event:StorageEvent)=>{
    if(event.key===key || event.key===null) readMode(event.newValue);
    if(event.key===sceneKey || event.key===null) readScene(event.newValue);
  };
  media.addEventListener('change',onSystem);
  window.addEventListener('storage',onStorage);
  window.addEventListener('popstate',readPreview);
  const stop=watchEffect(()=>{
    document.documentElement.dataset.scene=scene.value;
    document.documentElement.dataset.theme=resolved.value;
    document.documentElement.setAttribute('theme-mode',resolved.value);
    const dark=resolved.value==='dark';
    const tint=scene.value==='coast' ? (dark?'#171f2e':'#fcfaf4') : (dark?'#1c1e26':'#faf8f2');
    document.querySelector('meta[name="theme-color"]')?.setAttribute('content',tint);
  });
  return ()=>{
    stop();
    media.removeEventListener('change',onSystem);
    window.removeEventListener('storage',onStorage);
    window.removeEventListener('popstate',readPreview);
  };
}
