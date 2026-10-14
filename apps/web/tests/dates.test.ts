import assert from 'node:assert/strict';
import test from 'node:test';
import { calendarWeek, dateOutsideRange, quickDate, resolveSelectedDay } from '../src/domain/dates.ts';

test('日期选择按本地日历比较，开始截止边界允许选择，可清空约束',()=>{
  assert.equal(dateOutsideRange(new Date(2026,9,8,23,59),'2026-10-08','2026-10-10'),false);
  assert.equal(dateOutsideRange(new Date(2026,9,10,0,1),'2026-10-08','2026-10-10'),false);
  assert.equal(dateOutsideRange(new Date(2026,9,7),'2026-10-08',''),true);
  assert.equal(dateOutsideRange(new Date(2026,9,11),'','2026-10-10'),true);
  assert.equal(dateOutsideRange(new Date(2026,9,7),'',''),false);
});

test('今天明天快捷项跨月跨年不偏移日期，且不能绕过开始截止范围',()=>{
  const now=new Date(2026,11,31,23,30);
  assert.equal(quickDate(0,'','',now),'2026-12-31');
  assert.equal(quickDate(1,'','',now),'2027-01-01');
  assert.equal(quickDate(1,'','2026-12-31',now),null);
  assert.equal(quickDate(0,'2027-01-01','',now),null);
});

test('周日期按本地日历从周一到周日，跨年和周日不会错周',()=>{
  const dates=calendarWeek(new Date(2027,0,1,23,30));
  assert.deepEqual(dates.map(day=>day.date),['2026-12-28','2026-12-29','2026-12-30','2026-12-31','2027-01-01','2027-01-02','2027-01-03']);
  assert.deepEqual(dates.map(day=>day.label),['一','二','三','四','五','六','日']);
  assert.equal(dates[4]?.day,1);
  assert.equal(calendarWeek(new Date(2027,0,3))[0]?.date,'2026-12-28');
});

test('选择日期仅接受真实日历日期，缺失或无效查询回到今天',()=>{
  assert.equal(resolveSelectedDay('2026-10-10','2026-10-09'),'2026-10-10');
  for(const value of [undefined,null,['2026-10-10'],'2026-02-30','2026-13-01','10-10','']) {
    assert.equal(resolveSelectedDay(value,'2026-10-09'),'2026-10-09');
  }
});
