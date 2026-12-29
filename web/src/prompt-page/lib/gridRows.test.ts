import { expect, test } from 'vitest';
import { gridOf, gridRows } from './gridRows';

const space = { gutter: 16, foot: 56, cell: 330 };

test('一行几格照这一栏多宽分：侧栏开着的平常窗口四格，最窄的一格；画面都是 16:9', () => {
  expect([1298, 1784, 1088, 868, 464, 300].map((width) => gridOf(width, space).columns)).toEqual([4, 5, 3, 3, 1, 1]);
  const [first] = gridRows(1, 1298, space), box = first!.boxes[0]!;
  expect(Math.abs(box.w / (box.h - space.foot) - 16 / 9)).toBeLessThan(0.02);
});

test('照先后一格格往下排，一样高，左右顶到两边、隔得一样宽；最后一行有几格是几格（防：剩一格的被拉满一行）', () => {
  const rows = gridRows(9, 1298, space);
  expect(rows.map((one) => one.boxes.length)).toEqual([4, 4, 1]);
  expect(new Set(rows.map((one) => one.height)).size).toBe(1);
  const [a, b, c, d] = rows[0]!.boxes;
  expect([a!.x, d!.x + d!.w]).toEqual([0, 1298]);
  expect([b!.x - a!.x - a!.w, c!.x - b!.x - b!.w, d!.x - c!.x - c!.w]).toEqual([16, 16, 16]);
  expect(rows[2]!.boxes[0]).toEqual(a);
});
