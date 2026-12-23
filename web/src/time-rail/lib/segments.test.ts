// 时间轴的一段段（DESIGN.md「规模」时间轴，照新原型 推特.js 的 scrubber）：最近 30 天每天一段、更早每月一段，
// 一屏放不下时从最早的一年起整年并成一段；等间距排，天和月之间空一格。「现在」由调用方传进来，检查里好固定。
import { describe, expect, it } from 'vitest';
import { layoutRail, mergeYears, railEdges, segmentAt, segmentsFrom, type Segment } from './segments';

const at = (y: number, m: number, d: number, h = 12) => new Date(y, m - 1, d, h);
const now = at(2026, 11, 11, 9);

describe('问后台条数用的分界', () => {
  it('最早那条的月初起每月一个，最近 30 天每天一个，最后是明天零点；从早到晚', () => {
    const edges = railEdges(at(2026, 8, 20), now, now);
    // 30 天前那天（10月13日）零点之前按月：8 月、9 月、10 月 1 日到 13 日
    expect(edges.slice(0, 4)).toEqual([new Date(2026, 7, 1), new Date(2026, 8, 1), new Date(2026, 9, 1), new Date(2026, 9, 13)]);
    expect(edges.at(-2)).toEqual(new Date(2026, 10, 11));
    expect(edges.at(-1)).toEqual(new Date(2026, 10, 12));
    expect(edges.length).toBe(3 + 30 + 1);
    expect(edges.every((one, i) => i === 0 || one > edges[i - 1]!)).toBe(true);
  });

  it('最早那条就在 30 天里：不要月的分界', () => {
    const edges = railEdges(at(2026, 11, 1), now, now);
    expect(edges[0]).toEqual(new Date(2026, 9, 13));
    expect(edges.length).toBe(31);
  });

  it('最新那条比「现在」还晚（电脑的钟拨过）：最后一个分界跟着往后，那条也数得到', () => {
    const late = at(2026, 11, 13, 8);
    expect(railEdges(at(2026, 11, 1), late, now).at(-1)!.getTime()).toBeGreaterThan(late.getTime());
  });
});

describe('一段段', () => {
  const edges = [new Date(2026, 8, 1), new Date(2026, 9, 1), new Date(2026, 9, 13), new Date(2026, 9, 14), new Date(2026, 9, 15)];

  it('新的在前；记着每段几条、最新那条排第几；空的段不要', () => {
    const segs = segmentsFrom(edges, [5, 0, 2, 3], now);
    expect(segs.map((s) => [s.kind, s.count, s.first])).toEqual([
      ['day', 3, 0],
      ['day', 2, 3],
      ['month', 5, 5],
    ]);
    expect(segs[0]!.from).toEqual(new Date(2026, 9, 14));
    expect(segs[2]!.to).toEqual(new Date(2026, 9, 1));
  });

  it('条数和分界对不上（后台回错了）：不画', () => {
    expect(segmentsFrom(edges, [1, 2], now)).toEqual([]);
  });

  it('找某一刻在哪一段；比最新的还新算第一段，比最早的还早算最后一段', () => {
    const segs = segmentsFrom(edges, [5, 0, 2, 3], now);
    expect(segmentAt(segs, new Date(2026, 9, 13, 18))).toBe(1);
    expect(segmentAt(segs, new Date(2026, 8, 3))).toBe(2);
    expect(segmentAt(segs, new Date(2027, 0, 1))).toBe(0);
    expect(segmentAt(segs, new Date(2020, 0, 1))).toBe(2);
    expect(segmentAt([], now)).toBe(-1);
  });
});

/** 从 2021 年 1 月到 2025 年 12 月每月一段，再加 2026 年 1 月头几天每天一段（「现在」是 1 月 30 日，天从 1 月 1 日算起） */
const jan30 = at(2026, 1, 30);
function years(days = 3): Segment[] {
  const edges: Date[] = [];
  for (let y = 2021; y <= 2025; y++) for (let m = 0; m < 12; m++) edges.push(new Date(y, m, 1));
  for (let d = 0; d <= days; d++) edges.push(new Date(2026, 0, 1 + d));
  return segmentsFrom(edges, edges.slice(1).map(() => 1), jan30);
}

const sizes = { step: 10, min: 6, pad: 16 };

describe('一屏放不下时整年并成一段', () => {
  it('从最早的一年起并，并到放得下为止；最近的几天和月不动', () => {
    const segs = years();
    expect(segs.length).toBe(3 + 60);
    expect(segs.slice(0, 4).map((s) => s.kind)).toEqual(['day', 'day', 'day', 'month']);
    // 间距至少 6、只放得下 41 个间距（63 段要 63 个：62 个，加天和月之间空的一格）：并掉 2021 还要 52 个，再并 2022 正好 41 个
    const merged = mergeYears(segs, 41 * 6 + 2 * 16, sizes);
    expect(merged.filter((s) => s.kind === 'year').map((s) => s.from.getFullYear())).toEqual([2022, 2021]);
    expect(merged.filter((s) => s.kind === 'month').length).toBe(36);
    const year2021 = merged.at(-1)!;
    expect([year2021.count, year2021.first, year2021.from, year2021.to]).toEqual([12, 3 + 48, new Date(2021, 0, 1), new Date(2022, 0, 1)]);
  });

  it('放得下就不并；都并成年了还放不下，就到此为止', () => {
    expect(mergeYears(years(), 1000, sizes)).toEqual(years());
    expect(mergeYears(years(), 10, sizes).filter((s) => s.kind === 'month')).toEqual([]);
  });
});

describe('每一根摆在哪', () => {
  it('等间距；天和月之间空一格；上下各多出 pad；放得宽时间距最大 10', () => {
    const segs = years(2).slice(0, 4);
    const { ys, step, height } = layoutRail(segs, 400, sizes);
    expect(step).toBe(10);
    expect(ys).toEqual([16, 26, 46, 56]);
    expect(height).toBe(56 + 16);
  });

  it('根数多了间距变小，最小 6（再小该并成年了）', () => {
    const segs = years();
    expect(layoutRail(segs, 500, sizes).step).toBeCloseTo((500 - 32) / 63);
    expect(layoutRail(segs, 100, sizes).step).toBe(6);
  });
});
