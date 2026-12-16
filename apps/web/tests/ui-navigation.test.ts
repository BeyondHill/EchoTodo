import assert from 'node:assert/strict';
import test from 'node:test';
import { monthGrid, swipeDirection, themeFor } from '../src/domain/navigation.ts';

test('迷你月历从周一开始，整周补齐，正确跨年和显示闰日',()=>{
  const grid=monthGrid('2026-12-16');
  assert.equal(grid[0],'2026-11-30');
  assert.equal(grid.at(-1),'2027-01-03');
  assert.equal(monthGrid('2024-02-01').includes('2024-02-29'),true);
  assert.equal(monthGrid('2026-02-01').length,35);
  assert.equal(monthGrid('2026-03-01').length,42);
});
test('只识别明显的横向滑动，纵向滚动、斜滑和短按不触发',()=>{
  assert.equal(swipeDirection(94,18),'right');
  assert.equal(swipeDirection(-90,20),'left');
  assert.equal(swipeDirection(16,0),null);
  assert.equal(swipeDirection(90,100),null);
  assert.equal(swipeDirection(-100,75),null);
});
test('主题默认跟随系统，手动颜色优先，忽略错误缓存',()=>{
  assert.equal(themeFor('system',true),'dark');
  assert.equal(themeFor('light',true),'light');
  assert.equal(themeFor('dark',false),'dark');
  assert.equal(themeFor('unknown',false),'light');
});
