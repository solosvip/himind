import { expect, test } from 'vitest';
import { passing } from './pointing';

test('往右边那一栏走的，斜着擦过题目也不算指着它', () => {
  expect(passing({ x: 100, y: 200 }, { x: 140, y: 200 })).toBe(true);
  expect(passing({ x: 100, y: 200 }, { x: 140, y: 230 })).toBe(true);
});

test('上下挑题目、往左回来的，都算在挑', () => {
  expect(passing({ x: 100, y: 200 }, { x: 100, y: 240 })).toBe(false);
  expect(passing({ x: 100, y: 200 }, { x: 120, y: 240 })).toBe(false);
  expect(passing({ x: 500, y: 200 }, { x: 460, y: 200 })).toBe(false);
});
