import { expect, test } from 'vitest';
import { columnsOf, noteRows, sameDay, type Note } from './textRows';

const SPACE = { gap: 50, top: 40 };
const notes = (...high: number[]): Note[] => high.map((one) => ({ high: one, coming: false, today: false }));
const orders = (some: readonly Note[], width = 1100, sorted = true) => noteRows(some, width, SPACE, sorted).map((one) => one.order);

test('窗口多宽排几条：平常三条，窄了两条、一条，很宽才四条', () => {
  expect([400, 640, 999, 1000, 1298, 1640].map(columnsOf)).toEqual([1, 2, 2, 3, 3, 4]);
});

test('从高到低排，长短差不多的挨着；一排照最高的那条留地方，几列正好占满（防：一条很长、旁边两条只有一行，中间空出一大块）', () => {
  const some = notes(20, 140, 60, 140, 20, 80), rows = noteRows(some, 1100, SPACE, true);
  expect(rows.map((one) => [one.order, one.height])).toEqual([[[1, 3, 5], 180], [[2, 0, 4], 100]]);
  const [first, , last] = rows[0]!.boxes;
  expect([first!.x, last!.x + last!.w, last!.h]).toEqual([0, 1100, 180]);
});

test('搜着、筛着照原来的先后', () => {
  expect(orders(notes(20, 140, 60, 80), 1100, false)).toEqual([[0, 1, 2], [3]]);
});

test('正在来的、当天刚存的排在最前面；占不满一排的，拿不比它们高的补上，都比它们高就拿最矮的（防：刚存的很短，旁边硬塞一条六行的）', () => {
  const some = notes(140, 100, 60, 20, 80);
  some[4] = { ...some[4]!, today: true };
  expect(orders(some)).toEqual([[4, 2, 3], [0, 1]]);
  some[3] = { ...some[3]!, coming: true, high: 90 };
  some[4] = { ...some[4]!, high: 30 };
  expect(orders(some)).toEqual([[3, 4, 2], [0, 1]]);
  const tall = notes(140, 100, 60, 20);
  tall[3] = { ...tall[3]!, today: true };
  expect(orders(tall)).toEqual([[3, 2, 1], [0]]);
});

test('是不是当天照北京时间算（防：这台电脑的时区不一样，早上存的到下午就不算今天）', () => {
  const at = (text: string) => new Date(`${text}:00+08:00`);
  expect([sameDay(at('2026-12-30T00:05'), at('2026-12-30T23:50')), sameDay(at('2026-12-29T23:59'), at('2026-12-30T00:01'))]).toEqual([true, false]);
});
