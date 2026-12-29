import { expect, test } from 'vitest';
import type { Box } from './mosaic';
import { alignRows } from './seams';

const GAP = 8, WALL = 1200;
/** 一行：各格从哪起，最后一格到 end */
const line = (starts: number[], y = 0, h = 200, end = WALL): Box[] => starts.map((x, k) => ({ x, y, w: (starts[k + 1] ?? end + GAP) - GAP - x, h }));
const row = (boxes: Box[], height = 200) => ({ height, boxes });
const starts = (rows: ReturnType<typeof alignRows>) => rows.map((one) => one.boxes.map((box) => box.x));

test('上下两排的缝只差几像素：上面的对到下面那条，一路对上去；下面的不动，四边和缝照旧', () => {
  const rows = alignRows([row(line([0, 611])), row(line([0, 605])), row(line([0, 600, 900]))], GAP);
  expect(starts(rows)).toEqual([[0, 600], [0, 600], [0, 600, 900]]);
  for (const { boxes } of rows) {
    boxes.forEach((box, k) => k && expect(box.x - (boxes[k - 1]!.x + boxes[k - 1]!.w)).toBe(GAP));
    expect(boxes.at(-1)!.x + boxes.at(-1)!.w).toBe(WALL);
  }
});

test('差得多的本来就是两条缝；有一格要裁掉太多的也不动', () => {
  expect(starts(alignRows([row(line([0, 620])), row(line([0, 600]))], GAP))).toEqual([[0, 620], [0, 600]]);
  const asked: number[] = [];
  const rows = alignRows([row(line([0, 605])), row(line([0, 600]))], GAP, (at, index) => (asked.push(at, index), index !== 1));
  expect([starts(rows), asked]).toEqual([[[0, 605], [0, 600]], [0, 0, 0, 1]]);
});

test('一排里一块套一块的也对：左右两列各自的横缝、上下两行各自的竖缝', () => {
  // 左边一列上下两格，右边一列上下两格，横缝差 6
  const columns = [{ x: 0, y: 0, w: 596, h: 294 }, { x: 0, y: 302, w: 596, h: 298 }, { x: 604, y: 0, w: 596, h: 300 }, { x: 604, y: 308, w: 596, h: 292 }];
  expect(alignRows([row(columns, 600)], GAP)[0]!.boxes.map((one) => [one.y, one.h])).toEqual([[0, 300], [308, 292], [0, 300], [308, 292]]);
  const lines = [...line([0, 705], 0, 300), ...line([0, 700], 308, 292)];
  expect(starts(alignRows([row(lines, 600)], GAP))).toEqual([[0, 700, 0, 700]]);
});

test('最下面一排没铺满：上面的缝对到它的右边', () => {
  expect(starts(alignRows([row(line([0, 605])), row(line([0], 0, 200, 592))], GAP))).toEqual([[0, 600], [0]]);
});

test('一排都没有、只有一排一格的，原样', () => {
  expect(alignRows([], GAP)).toEqual([]);
  expect(alignRows([row(line([0]))], GAP)).toEqual([row(line([0]))]);
});
