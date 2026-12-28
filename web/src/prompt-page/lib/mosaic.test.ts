import { describe, expect, test } from 'vitest';
import { bandBoxes, bandsOf, mosaicSizes, type Box } from './mosaic';

const GAP = 8;
/** 见得到的几种比例，来回排 */
const RATIOS = [0.8, 1.5, 0.67, 1, 1.78, 0.56, 1.33, 0.75, 2.35, 0.8, 0.5, 1.25, 1, 0.67, 3.5, 0.34, 1.78, 1.5];
const lay = (ratios: readonly number[], width: number, view = 900) => {
  const sizes = mosaicSizes(width, view, GAP);
  return { sizes, bands: bandsOf(ratios, sizes).map((band) => ({ band, ...bandBoxes(band, ratios, width, sizes) })) };
};
const across = (a: Box, b: Box) => a.y < b.y + b.h && b.y < a.y + a.h;
const above = (a: Box, b: Box) => a.x < b.x + b.w && b.x < a.x + a.w;

describe('一排怎么拼', () => {
  test.each([1786, 1144, 860, 640, 464])('墙 %i 宽：四边都齐，缝处处一样宽，一张也不裁', (width) => {
    const { bands } = lay(RATIOS, width);
    expect(bands.flatMap(({ band }) => Array.from({ length: band.to - band.from }, (_, k) => band.from + k))).toEqual(RATIOS.map((_, index) => index));
    for (const { band, height, boxes } of bands) {
      expect([Math.min(...boxes.map((one) => one.x)), Math.min(...boxes.map((one) => one.y))]).toEqual([0, 0]);
      expect([Math.max(...boxes.map((one) => one.x + one.w)), Math.max(...boxes.map((one) => one.y + one.h))]).toEqual([width, height]);
      for (const box of boxes) {
        if (box.x) expect(boxes.some((one) => one.x + one.w + GAP === box.x && across(one, box))).toBe(true);
        if (box.y) expect(boxes.some((one) => one.y + one.h + GAP === box.y && above(one, box))).toBe(true);
        expect(boxes.some((one) => one !== box && across(one, box) && above(one, box))).toBe(false);
      }
      boxes.forEach(({ w, h }, k) => {
        const ratio = RATIOS[band.from + k]!;
        expect(Math.abs(w / ratio - h)).toBeLessThanOrEqual(1 + 1 / ratio);
      });
    }
  });

  test('排出来有大有小、有主角（防：退回一样大的格子）；没有挤成一小条的', () => {
    const { sizes, bands } = lay(RATIOS, 1786);
    for (const { boxes } of bands) {
      const areas = boxes.map((one) => one.w * one.h).sort((a, b) => b - a);
      expect(areas[0]! / areas.at(-1)!).toBeGreaterThan(1.4);
      expect(Math.min(...boxes.map((one) => Math.min(one.w, one.h)))).toBeGreaterThan(sizes.least / 3);
    }
  });

  test('只有两三张：靠左排一行，不撑满（防：三张图撑成三面墙那么大）', () => {
    const { sizes, bands } = lay([0.8, 1.5, 1], 1786);
    expect(bands).toHaveLength(1);
    const { height, boxes } = bands[0]!;
    expect(height).toBeLessThanOrEqual(Math.ceil(sizes.few));
    expect(new Set(boxes.map((one) => one.y))).toEqual(new Set([0]));
    expect(boxes[1]!.x - (boxes[0]!.x + boxes[0]!.w)).toBe(GAP);
    expect(boxes[2]!.x + boxes[2]!.w).toBeLessThan(1786);
  });

  test('一张都没有：什么都不排；同样几张图、同样宽，每回排得一样', () => {
    expect(lay([], 1144).bands).toEqual([]);
    expect(lay(RATIOS, 1144)).toEqual(lay(RATIOS, 1144));
  });
});
