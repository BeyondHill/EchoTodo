import assert from 'node:assert/strict';
import test from 'node:test';
import {
  HALL_CATEGORIES,
  HALL_CATEGORY_LABELS,
  hallCapacityText,
  hallDisplayName,
  isHallHabitFull,
} from '../src/domain/hall.ts';

test('打卡大厅分类、容量与成员显示名辅助函数正确工作', () => {
  assert.equal(HALL_CATEGORIES.length, 6);
  assert.equal(HALL_CATEGORY_LABELS.morning, '早起');
  assert.equal(hallDisplayName('小回响', 'echo'), '小回响');
  assert.equal(hallDisplayName('', 'echo'), '@echo');
  assert.equal(hallCapacityText(12, 50), '12 / 50 人');
  assert.equal(hallCapacityText(12, 0), '12 人参与');
  assert.equal(isHallHabitFull({ memberCount: 50, maxMembers: 50, joined: false }), true);
  assert.equal(isHallHabitFull({ memberCount: 50, maxMembers: 50, joined: true }), false);
  assert.equal(isHallHabitFull({ memberCount: 99, maxMembers: 0, joined: false }), false);
});
