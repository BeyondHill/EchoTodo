import assert from 'node:assert/strict';
import test from 'node:test';
import { mergeEdits } from '../src/domain/edits.ts';

test('重新应用草稿保留其他标签页的无关字段，不覆盖同字段并发修改', () => {
  const original={id:'1',title:'首页',nextStep:'做导航',status:'todo'};
  const current={...original,nextStep:'做卡片'};
  assert.deepEqual(mergeEdits(original,current,{...original,title:'首页线框'}),{...current,title:'首页线框'});
  assert.throws(()=>mergeEdits(original,current,{...original,nextStep:'做底栏'}),/同一内容/);
  assert.throws(()=>mergeEdits(original,undefined,original),/不存在/);
});
