import assert from 'node:assert/strict';
import test from 'node:test';
import { calendarFestival } from '../src/domain/dates.ts';

test('固定公历节日仅标当天，不将整个假期自动标为节日',()=>{
  assert.equal(calendarFestival('2026-01-01'),'元旦');
  assert.equal(calendarFestival('2026-05-01'),'劳动节');
  assert.equal(calendarFestival('2026-10-01'),'国庆');
  assert.equal(calendarFestival('2026-10-02'),null);
  assert.equal(calendarFestival('2026-10-09'),null);
});

test('传统节日跟随农历变化，不固定为某个公历日期',()=>{
  assert.equal(calendarFestival('2026-02-17'),'春节');
  assert.equal(calendarFestival('2026-03-03'),'元宵');
  assert.equal(calendarFestival('2026-06-19'),'端午');
  assert.equal(calendarFestival('2026-09-25'),'中秋');
  assert.equal(calendarFestival('2025-05-31'),'端午');
  assert.equal(calendarFestival('2025-06-19'),null);
});

test('节日重合保留两个名称，闰月与无效日期不误标',()=>{
  assert.equal(calendarFestival('2020-10-01'),'国庆·中秋');
  assert.equal(calendarFestival('2009-06-27'),null); // 闰五月初五不是端午。
  for(const date of ['','2026-02-30','2026-13-01','invalid'])assert.equal(calendarFestival(date),null);
});
