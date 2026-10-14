import assert from 'node:assert/strict';
import { test } from 'node:test';
import { createPinia, setActivePinia } from 'pinia';
import { usePet } from '../src/state/usePet.ts';

function storage(value:string|null=null,fail=false) {
  Object.defineProperty(globalThis,'localStorage',{configurable:true,value:{getItem:()=>value,setItem:(_key:string,next:string)=>{if(fail)throw new Error('blocked');value=next;}}});
  return ()=>value;
}
test('隐藏先保存，失败保持原偏好；重启恢复成功保存的偏好',()=>{
  setActivePinia(createPinia());
  const read=storage();const pet=usePet();
  const stop=pet.startRuntime();
  assert.equal(pet.setHidden(true),true);
  assert.equal(pet.hidden,true);
  assert.equal(JSON.parse(read()!).hidden,true);
  stop();setActivePinia(createPinia());
  const reopened=usePet();const cleanup=reopened.startRuntime();
  assert.equal(reopened.hidden,true);cleanup();
  storage(null,true);
  assert.equal(reopened.setHidden(false),false);
  assert.equal(reopened.hidden,true);
  assert.ok(reopened.error);
});
test('损坏偏好不静默覆盖，默认显示并提示',()=>{
  setActivePinia(createPinia());const read=storage('{bad');
  const pet=usePet();const stop=pet.startRuntime();
  assert.equal(pet.hidden,false);assert.ok(pet.error);assert.equal(read(),'{bad');stop();
});
test('新反馈替代旧计时器，优先保留任务反馈，卸载清理',context=>{
  context.mock.timers.enable({apis:['setTimeout','Date'],now:0});
  setActivePinia(createPinia());storage();const pet=usePet();const stop=pet.startRuntime();
  pet.show('happy');context.mock.timers.tick(3000);
  pet.show('tired');assert.equal(pet.feedback?.state,'happy');
  pet.show('celebrate');const id=pet.eventId;
  context.mock.timers.tick(1000);assert.equal(pet.feedback?.state,'celebrate');
  context.mock.timers.tick(3000);assert.equal(pet.feedback,null);assert.equal(pet.eventId,id);
  pet.show('encourage');stop();context.mock.timers.tick(4000);assert.equal(pet.feedback,null);
});
