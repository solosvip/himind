// 长列表每行多高：量过的用真实值，没量过的估一次记住，宽度变了才重估；换一批行时丢掉不在这批里的；第几行在哪、某处落在第几行。
import { expect, test } from 'vitest';
import { createHeights } from './heights';

interface Row {
  id: number;
  /** 估的时候每 100 宽算一行 20 高 */
  size: number;
}

function table() {
  const guesses: number[] = [];
  const heights = createHeights<Row>(
    (row) => row.id,
    (row, width) => {
      guesses.push(row.id);
      return Math.ceil((row.size * 100) / width) * 20;
    },
  );
  return { heights, guesses };
}

const rows = (...sizes: number[]) => sizes.map((size, i) => ({ id: i + 1, size }));

test('没量过的先估：第几行在哪是前面各行估的高一路加起来', () => {
  const { heights } = table();
  heights.setWidth(100, new Set());
  heights.setRows(rows(1, 2, 3));
  expect([0, 1, 2, 3].map((i) => heights.offset(i))).toEqual([0, 20, 60, 120]);
  expect(heights.count).toBe(3);
});

test('量过的用真实值，后面的行跟着挪', () => {
  const { heights } = table();
  heights.setWidth(100, new Set());
  heights.setRows(rows(1, 1, 1));
  expect(heights.measure(2, 50)).toBe(true);
  expect(heights.offset(3)).toBe(90);
  // 防：量到一样的也当成变了，每帧都重算整张表
  expect(heights.measure(2, 50)).toBe(false);
});

test('估过的记着：再算位置不再估（几千行时每量一行都重估会卡）', () => {
  const { heights, guesses } = table();
  heights.setWidth(100, new Set());
  heights.setRows(rows(1, 1, 1));
  heights.offset(3);
  heights.measure(1, 30);
  heights.offset(3);
  expect(guesses).toEqual([1, 2, 3]);
});

test('宽度变了：按新宽度重估，量过的只留画着的那几行', () => {
  const { heights } = table();
  heights.setWidth(100, new Set());
  heights.setRows(rows(2, 2, 2));
  heights.measure(1, 33);
  heights.measure(2, 44);
  heights.setWidth(200, new Set([2]));
  // 第 1 行文字会重新折行：丢掉量过的、按新宽度估（20）；第 2 行画着，留着等重量
  expect([1, 2, 3].map((i) => heights.offset(i) - heights.offset(i - 1))).toEqual([20, 44, 20]);
});

test('换一批行：位置照新的一批算，不在这批里的量过的丢掉', () => {
  const { heights } = table();
  heights.setWidth(100, new Set());
  heights.setRows(rows(1, 1, 1));
  heights.measure(3, 70);
  heights.measure(1, 10);
  heights.setRows([{ id: 3, size: 1 }, { id: 4, size: 1 }]);
  expect(heights.offset(1)).toBe(70);
  expect(heights.offset(2)).toBe(90);
  // 第 1 行回到这一批时重新估，不用早先量的
  heights.setRows([{ id: 1, size: 1 }]);
  expect(heights.offset(1)).toBe(20);
});

test('某处落在第几行：落在两行交界算下面那行；在头上面、尾下面算第一行、最后一行', () => {
  const { heights } = table();
  heights.setWidth(100, new Set());
  heights.setRows(rows(1, 2, 3));
  expect([-5, 0, 19, 20, 59, 60, 119, 500].map((y) => heights.indexAt(y))).toEqual([0, 0, 0, 1, 1, 2, 2, 2]);
});

test('一行都没有：第几行是 0，总高是 0', () => {
  const { heights } = table();
  heights.setWidth(100, new Set());
  heights.setRows([]);
  expect(heights.indexAt(30)).toBe(0);
  expect(heights.offset(0)).toBe(0);
  expect(heights.offset(5)).toBe(0);
});
