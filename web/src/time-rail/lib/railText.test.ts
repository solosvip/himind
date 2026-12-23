// 时间轴旁的浮条、滚动时浮出的日期怎么写（日期照 shared 的 dateText：今年不写年份，数字和汉字之间不空格）
import { describe, expect, it } from 'vitest';
import { chipText, segmentText } from './railText';
import type { Segment } from './segments';

const now = new Date(2026, 10, 11, 9);
const seg = (kind: Segment['kind'], from: Date, to: Date): Segment => ({ kind, from, to, count: 1, first: 0 });

describe('浮条上写这一段的时间', () => {
  it('今天、昨天；更早的天写日期和星期几，往年的带年份', () => {
    expect(segmentText(seg('day', new Date(2026, 10, 11), new Date(2026, 10, 12)), now)).toBe('今天');
    expect(segmentText(seg('day', new Date(2026, 10, 10), new Date(2026, 10, 11)), now)).toBe('昨天');
    expect(segmentText(seg('day', new Date(2026, 9, 17), new Date(2026, 9, 18)), now)).toBe('10月17日 周六');
    const jan2 = new Date(2027, 0, 2, 9);
    expect(segmentText(seg('day', new Date(2026, 11, 30), new Date(2026, 11, 31)), jan2)).toBe('2026年12月30日 周三');
  });

  it('月、年都带年份', () => {
    expect(segmentText(seg('month', new Date(2026, 2, 1), new Date(2026, 3, 1)), now)).toBe('2026年3月');
    expect(segmentText(seg('year', new Date(2024, 0, 1), new Date(2025, 0, 1)), now)).toBe('2024年');
  });
});

describe('滚动时浮出的日期', () => {
  it('写眼前那条是哪天存的，不写星期几', () => {
    expect(chipText(new Date(2026, 10, 11, 1), now)).toBe('今天');
    expect(chipText(new Date(2026, 10, 10, 23, 59), now)).toBe('昨天');
    expect(chipText(new Date(2026, 9, 17, 8), now)).toBe('10月17日');
    expect(chipText(new Date(2025, 9, 17, 8), now)).toBe('2025年10月17日');
  });
});
