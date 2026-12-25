import { describe, expect, test } from 'vitest';
import { barAt, barHeight, barPlaces, yearMarks } from './timelineBars';
import { monthKey } from './timeCue';
import { columnsOf, tierFor, verticalStep, wallLayout, type WallSizes } from './wallLayout';

const SIZES: WallSizes = {
  top: 44, heading: 36, groupGap: 48, labelUp: 28, soloCover: 560, soloWidth: 1040,
  tiers: { s: { min: 240, gapX: 24, gapY: 40, text: 76 }, m: { min: 300, gapX: 24, gapY: 44, text: 90 }, l: { min: 420, gapX: 24, gapY: 48, text: 96 } },
};
const saved = (count: number, first = 1) => Array.from({ length: count }, (_, i) => ({ id: first + i, savedAt: new Date(2026, 11 - Math.floor(i / 6), 5) }));
const main = (count: number, more = {}) => ({ key: 'main', items: saved(count), tier: tierFor(count), months: true, ...more });

describe('GitHub 首页那面墙怎么排（GitHub这条线第 11 张）', () => {
  test('剩得越少封面越大', () => expect([1, 2, 12, 13, 48, 49, 400].map(tierFor)).toEqual(['x', 'l', 'l', 'm', 'm', 's', 's']));

  test('从最窄到很宽：左边贴 0、右边正好到头，都是整数，封面能对半分（防：右边差一两个像素，和输入框对不齐）', () => {
    for (const size of Object.values(SIZES.tiers)) {
      for (let width = 250; width < 2600; width += 7) {
        const { xs, tile } = columnsOf(width, size);
        expect([xs[0], tile % 2, ...xs.map((x) => x % 1)].every((n) => n === 0), `${width}`).toBe(true);
        if (xs.length > 1) expect(xs.at(-1)! + tile, `${width}`).toBe(width);
        xs.slice(1).forEach((x, i) => expect(x - xs[i]! - tile).toBeGreaterThanOrEqual(size.gapX));
      }
    }
  });

  test('同一排一样高、排和排不叠；每个月头一块上面写月份，头一个写全年份', () => {
    const { boxes, labels, order } = wallLayout([main(60)], 1088, SIZES);
    expect(order).toHaveLength(60);
    const [first, second, below] = [boxes.get(1)!, boxes.get(2)!, boxes.get(5)!];
    expect([first.y, second.y, first.x, below.x]).toEqual([44, 44, 0, 0]);
    expect(below.y - first.y - first.h).toBe(40);
    expect(labels.slice(0, 2).map(({ text, y, year }) => [text, y, year])).toEqual([['2026 年 12 月', 16, true], ['11 月', below.y - 28, false]]);
  });

  test('开着详情变窄：大的排不下两列就换小一档', () => {
    const tierAt = (width: number) => wallLayout([main(6)], width, SIZES).boxes.get(1)!.tier;
    expect([1088, 700, 592].map(tierAt)).toEqual(['l', 'm', 's']);
  });

  test('有标题的那一堆：上面不多留写月份的那一截；收着的只占标题；就剩一个的摆成一大块', () => {
    const headed = wallLayout([main(6, { heading: '新收藏的' }), { key: 'weak', items: saved(9, 100), tier: 's', heading: '部分匹配', collapsed: true }], 1088, SIZES);
    expect(headed.headings.get('main')).toBe(16);
    expect(headed.boxes.get(1)!.y).toBe(16 + 36);
    expect(headed.boxes.has(100)).toBe(false);
    expect(headed.height).toBe(headed.headings.get('weak')! + 36);
    expect(wallLayout([main(1)], 1088, SIZES).boxes.get(1)).toEqual({ x: 0, y: 44, w: 1040, h: 250, coverW: 500, tier: 'x' });
  });

  test('↑↓ 走到正上方、正下方；换了一堆也接得上；到头是 null', () => {
    const layout = wallLayout([main(6), { key: 'weak', items: saved(3, 100), tier: 's', heading: '部分匹配' }], 1088, SIZES);
    expect(verticalStep(layout, 2, 1)).toBe(4);
    expect(verticalStep(layout, 5, 1)).toBe(100);
    expect(verticalStep(layout, 100, -1)).toBe(5);
    expect([verticalStep(layout, 1, -1), verticalStep(layout, 101, 1), verticalStep(layout, 999, 1)]).toEqual([null, null, null]);
  });
});

describe('时间轴那一排柱子', () => {
  test('多少根、多宽都从最左边排到最右边', () => {
    for (const count of [24, 25, 61, 140]) {
      for (let width = 320; width < 2000; width += 61) {
        const { xs, bar } = barPlaces(count, width);
        expect(xs).toHaveLength(count);
        expect(xs.at(-1)! + bar, `${count} 根 ${width}`).toBe(width);
      }
    }
  });

  test('有就看得见，没有是 0；最多的那个月顶到最高', () =>
    expect([0, 1, 400, 100].map((n) => barHeight(n, 400, { min: 6, max: 56 }))).toEqual([0, 6, 56, 28]));

  test('年份写在一月下面；头一根离下一个一月太近就不写（防：两个年份叠在一起）', () => {
    const places = barPlaces(24, 1088);
    expect(yearMarks(monthKey(new Date(2025, 5, 1)), places, 1088).map((one) => one.year)).toEqual([2025, 2026, 2027]);
    expect(yearMarks(monthKey(new Date(2025, 10, 1)), places, 1088).map((one) => one.year)).toEqual([2026, 2027]);
    expect([0, places.xs[3]! + 2, 5000].map((x) => barAt(x, places))).toEqual([0, 3, 23]);
  });
});
