import assert from 'node:assert/strict';
import test from 'node:test';
import { lunarDateLabel } from '../src/domain/dates.ts';

test('农历初一显示月份，其他日期使用中文日名',()=>{
  assert.deepEqual(lunarDateLabel('2026-02-17'),{label:'正月',full:'正月初一'});
  assert.deepEqual(lunarDateLabel('2026-09-25'),{label:'十五',full:'八月十五'});
  assert.deepEqual(lunarDateLabel('2024-02-09'),{label:'三十',full:'腊月三十'});
  assert.deepEqual(lunarDateLabel('2026-10-09'),{label:'廿九',full:'八月廿九'});
  assert.deepEqual(lunarDateLabel('2026-10-10'),{label:'九月',full:'九月初一'});
});

test('农历显示保留闰月信息，不混同普通月份',()=>{
  assert.deepEqual(lunarDateLabel('2025-07-25'),{label:'闰六月',full:'闰六月初一'});
});

test('无效公历日期不生成误导的农历，不影响月历其他内容',()=>{
  for(const day of ['','2026-02-30','2026-13-01','not-a-date'])assert.equal(lunarDateLabel(day),null);
});
