import { expect, test } from 'vitest';
import type { PictureChoice } from '../../bridge';
import { cropOf, swapRows } from './swapRows';

const choice = (url: string, width: number, height: number, over: Partial<PictureChoice> = {}): PictureChoice => ({
  url, tile: null, film: false, bare: false, src: `himind://files/item/1/${url}.webp`, width, height, current: false, ...over,
});
/** 一张 across × down 的拼图：一格格，再是整张 */
const sheet = (url: string, across: number, down: number, wide: number, high: number): PictureChoice[] => [
  ...Array.from({ length: across * down }, (_, n) => choice(url, across * wide, down * high, {
    tile: { x: (n % across) * wide, y: Math.floor(n / across) * high, width: wide, height: high },
  })),
  choice(url, across * wide, down * high),
];
const room = { width: 616, height: 520, least: 112, most: 200, gap: 6 };
const lay = (choices: readonly PictureChoice[], over: Partial<typeof room> = {}) => swapRows(choices, { ...room, ...over });

test('一两张的排一排，照最高的高，面板跟着收窄；很小的图也放大到一样高（防：三百像素的小图缩在格子中间，四周一圈灰）', () => {
  const one = lay([choice('a', 1200, 1500)]);
  expect([one.width, one.height, one.boxes]).toEqual([160, 200, [{ x: 0, y: 0, w: 160, h: 200, kind: 'plain' }]]);
  const two = lay([choice('a', 1200, 1500), choice('b', 300, 200)]);
  expect(two.boxes.map(({ x, w, h, inner }) => [x, w, h, inner])).toEqual([[0, 160, 200, undefined], [166, 300, 200, undefined]]);
  expect(two.width).toBe(466);
});

test('一排放不下的左右顶到边；能不滚就不滚，照放得下的最高一档', () => {
  const wall = lay([...sheet('a', 3, 2, 400, 400), ...sheet('b', 2, 2, 500, 500), choice('c', 1600, 900)]);
  expect([wall.width, wall.height <= room.height, wall.boxes.length]).toEqual([616, true, 13]);
  const rows = [...new Set(wall.boxes.map((one) => one.y))].map((y) => wall.boxes.filter((one) => one.y === y));
  const edges = rows.map((row) => [Math.min(...row.map((one) => one.x)), Math.max(...row.map((one) => one.x + one.w))]);
  expect(edges).toEqual([[0, 616], [0, 616], [0, 616]]);
  // 再高一档就要滚了：不然就是挑小了
  const high = wall.boxes[0]!.h, roomy = lay([...sheet('a', 3, 2, 400, 400), ...sheet('b', 2, 2, 500, 500), choice('c', 1600, 900)], { height: 9999 });
  expect(roomy.boxes[0]!.h).toBeGreaterThan(high);
});

test('一百多格的照最矮的排，自己滚（防：越缩越小，一格只剩指甲盖大）', () => {
  const wall = lay(Array.from({ length: 10 }, (_, n) => sheet(`长图${n}`, 2, 5, 540, 960)).flat());
  expect(wall.height).toBeGreaterThan(room.height);
  expect(Math.min(...wall.boxes.map((one) => one.h))).toBeGreaterThan(room.least * 0.8);
});

test('一格从整张上裁出来：整张放大到那一格正好铺满，别的都在外面；太长的只露上半截', () => {
  const [, second] = sheet('a', 3, 2, 400, 300);
  expect(cropOf(second!, 200, 150)).toEqual({ x: 200, y: 0, width: 600, height: 300 });
  // 比例差一点：左右匀着裁，上下从底下裁
  expect(cropOf(choice('a', 400, 400), 100, 90)).toEqual({ x: 0, y: 0, width: 100, height: 100 });
  expect(cropOf(choice('a', 440, 400), 100, 100)).toEqual({ x: 5, y: 0, width: 110, height: 100 });
  expect(cropOf(choice('长图', 1000, 9000), 125, 200)).toEqual({ x: 0, y: 0, width: 125, height: 1125 });
});
