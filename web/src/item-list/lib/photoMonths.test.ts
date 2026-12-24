import { describe, expect, it } from 'vitest';
import type { Item } from '../../bridge';
import { photoMonths } from './photoMonths';

const NOW = new Date(2026, 11, 24);
const saved = (...days: [number, number, number][]) => days.map(([y, m, d], id) => ({ id, savedAt: new Date(y, m - 1, d) }) as Item);
const whole = { head: true, tail: true };

describe('图片墙按月分段', () => {
  it('同一个月的一段；今年的只写月份，往年的带上年', () => {
    const months = photoMonths(saved([2026, 12, 20], [2026, 12, 1], [2026, 11, 30], [2025, 12, 3]), NOW, whole);
    expect(months?.map((one) => [one.text, one.from, one.to, one.count])).toEqual([['12月', 0, 2, 2], ['11月', 2, 3, 1], ['2025年12月', 3, 4, 1]]);
  });

  it('头尾两段只装了一截时不写几张', () => {
    const months = photoMonths(saved([2026, 12, 20], [2026, 11, 30], [2026, 10, 3]), NOW, { head: false, tail: false });
    expect(months?.map((one) => one.count)).toEqual([null, 1, null]);
  });

  it('不是从新到旧排的（按意思搜）不分段；一张都没有是空的', () => {
    expect(photoMonths(saved([2026, 11, 1], [2026, 12, 1]), NOW, whole)).toBeUndefined();
    expect(photoMonths([], NOW, whole)).toEqual([]);
  });
});
