import { describe, expect, it } from 'vitest';
import { dateLabels } from './dates';
import type { Soil } from './soil';

const soil = (starts: readonly string[], gap: number): Soil => ({
  top: 700,
  pitch: 5,
  dots: [],
  tufts: starts.map((start, i) => ({ heap: i, start, x: 100 + i * gap, bottom: 720 + i, wide: 20, fresh: i === starts.length - 1 })),
});

const WEEKS = ['2026-11-30', '2026-12-07', '2026-12-14', '2026-12-21'];

describe('点底下的日期', () => {
  it('各种分法各写各的样子', () => {
    const says = (grain: Parameters<typeof dateLabels>[1]) => dateLabels(soil(['2026-07-06'], 100), grain)[0]!.text;
    expect(['week', 'month', 'quarter', 'half', 'year'].map((grain) => says(grain as 'week'))).toEqual(['7.6', '7 月', '2026.7–9', '2026 下半年', '2026']);
  });

  it('放得下就都写，写在最低那一排底下，最新那一组标出来', () => {
    const labels = dateLabels(soil(WEEKS, 60), 'week');
    expect(labels.map((one) => one.text)).toEqual(['11.30', '12.7', '12.14', '12.21']);
    expect(new Set(labels.map((one) => one.y))).toEqual(new Set([735]));
    expect(labels.map((one) => one.fresh)).toEqual([false, false, false, true]);
  });

  it('挤了：两头一定写，中间的隔得开才写，谁也不压谁', () => {
    const labels = dateLabels(soil(WEEKS, 20), 'week');
    expect(labels.map((one) => one.text)).toEqual(['11.30', '12.21']);
    expect(labels[1]!.x - labels[0]!.x).toBeGreaterThanOrEqual(34);
  });

  it('最近更新点中的那一天写准确的日子，哪种分法都一样（防：只写「7 月」，看不出是哪天）', () => {
    const says = (grain: Parameters<typeof dateLabels>[1]) =>
      dateLabels(soil(['2026-07-06'], 100), grain, { day: '2026-07-09' }).filter((one) => one.lit).map((one) => one.text).join();
    expect(['week', 'month', 'quarter', 'half', 'year'].map((grain) => says(grain as 'week'))).toEqual(['7.9', '7.9', '2026.7.9', '2026.7.9', '2026.7.9']);
  });
});
