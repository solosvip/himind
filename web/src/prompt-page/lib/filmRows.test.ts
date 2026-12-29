import { expect, test } from 'vitest';
import { cutsOf } from './filmCuts';
import { frameAt, oneLine, partIn, shotsFor, spotAt, timeAt } from './filmRows';

/** 多长，各段到第几秒 */
const line = (seconds: number, w: number, ...ends: number[]) =>
  oneLine(cutsOf(seconds, ends.map((end, k) => ({ start: ends[k - 1] ?? 0, end, at: k, length: 1, line: null }))), w, 2);

test('几截照秒数分一行，首尾顶到两边、中间隔着缝；碎得很的缝跟着小，一截都不重叠（防：一百多段的，细线糊成一条）', () => {
  const { parts } = line(30, 302, 10, 20, 30);
  expect(parts.map(({ x, w }) => [x, w])).toEqual([[0, 99], [101, 100], [203, 99]]);
  const many = line(300, 330, ...Array.from({ length: 120 }, (_, k) => (k + 1) * 2.5)).parts;
  expect(many).toHaveLength(120);
  expect(many.at(-1)!.x + many.at(-1)!.w).toBe(330);
  expect(many.every((one, k) => one.w > 0 && one.x >= (many[k - 1] ? many[k - 1]!.x + many[k - 1]!.w : 0))).toBe(true);
});

test('指着的一处是第几秒，和放到那一秒时黑到哪，来回是同一处；指着缝的算前一截', () => {
  const one = line(58, 330, 8, 16, 25, 34, 43, 51, 58);
  for (const x of [0, 10, 77, 160, 250, 329]) expect(Math.abs(spotAt(one, timeAt(one, x)) - x)).toBeLessThanOrEqual(2);
  expect(partIn(one, timeAt(one, one.parts[1]!.x - 1))).toBe(0);
  expect([partIn(one, 0), partIn(one, 8), partIn(one, 99)]).toEqual([0, 1, 6]);
});

test('一截摆得下几格，就从它自己的那几格里匀着挑；一格都没有的用离它最近的', () => {
  const frames = Array.from({ length: 12 }, (_, n) => ({ at: n + 0.5, src: `f${n}` }));
  expect(shotsFor({ from: 0, to: 6, w: 600 }, frames, 291)).toEqual(['f1', 'f4']);
  expect(shotsFor({ from: 20, to: 22, w: 60 }, frames, 291)).toEqual(['f11']);
  expect(shotsFor({ from: 0, to: 6, w: 600 }, [], 291)).toEqual([]);
  expect([frameAt(3.6, frames), frameAt(3, [])]).toEqual(['f3', null]);
});
