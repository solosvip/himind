import { describe, expect, it } from 'vitest';
import type { River } from '../../bridge';
import { POINTS } from '../../strands';
import { NO_HEAP } from './plan';
import { saplingOf, type Sapling } from './sapling';

const DESK = { width: 1140, height: 830 };
/** 常见的几种窗口里，树那一块有多大 */
const SIZES = {
  宽: DESK,
  大屏: { width: 1624, height: 1010 },
  矮: { width: 804, height: 630 },
  更矮: { width: 704, height: 490 },
  窄: { width: 604, height: 630 },
  最小: { width: 504, height: 330 },
};

const heapsOf = (...saved: readonly (readonly [items: number, split?: number])[]): River['heaps'] =>
  saved.map(([items, split = 0], i) => ({ start: `2026-11-${String(2 + i * 7).padStart(2, '0')}`, items, loose: items - split }));

const startOf = ({ path }: Sapling['lines'][number]) => [path[0]!, path[1]!] as const;
const endOf = ({ path }: Sapling['lines'][number]) => [path[POINTS * 2 - 2]!, path[POINTS * 2 - 1]!] as const;

describe('知识树还空着时的小树苗', () => {
  it('一条收藏一个点、一根线，一条不多一条不少，线从土里自己那一组的点里长上来', () => {
    const grown = saplingOf(DESK, heapsOf([12], [30], [24], [52], [40], [72]));
    expect(grown.per).toBe(1);
    expect(grown.soil.dots).toHaveLength(230);
    expect(grown.lines).toHaveLength(230);
    for (const line of grown.lines) {
      const [x, y] = startOf(line);
      expect(grown.soil.dots.some((dot) => dot.heap === line.heap && Math.hypot(dot.x - x, dot.y - y) < 0.01)).toBe(true);
    }
  });

  it('拆过几条，就有几个实心的点、几根绿线，绿线都从实心的点里出来', () => {
    const grown = saplingOf(DESK, heapsOf([12, 3], [30], [24, 24]));
    const split = grown.soil.dots.filter((dot) => dot.used);
    const green = grown.lines.filter((line) => line.fresh);
    expect([split.length, green.length]).toEqual([27, 27]);
    const seats = new Set(split.map((dot) => `${dot.x},${dot.y}`));
    expect(grown.lines.every((line) => seats.has(startOf(line).join()) === line.fresh)).toBe(true);
  });

  it('收了几万条也只画几百根，每一组都有（防：窗口卡住；老的那几周一根线都没有）', () => {
    const grown = saplingOf(DESK, heapsOf([30000], [3], [18000], [400]));
    expect(grown.per).toBeGreaterThan(1);
    expect(grown.lines.length).toBeLessThanOrEqual(700);
    expect(new Set(grown.lines.map((line) => line.heap)).size).toBe(4);
  });

  it.each(Object.entries(SIZES))('%s窗口：七片叶子都在这一块里、都在框上面，每根线都长进叶子里、不伸出叶子的边', (_name, size) => {
    const grown = saplingOf(size, heapsOf([12, 2], [30], [72]));
    expect(grown.leaves).toHaveLength(7);
    for (const leaf of grown.leaves) {
      expect(leaf.x - leaf.radius).toBeGreaterThan(0);
      expect(leaf.x + leaf.radius).toBeLessThan(size.width);
      expect(leaf.y - leaf.radius).toBeGreaterThan(0);
      expect(leaf.y).toBeLessThan(grown.stone.top - 40);
    }
    for (const line of grown.lines) {
      const [x, y] = endOf(line);
      expect(Math.min(...grown.leaves.map((leaf) => Math.hypot(leaf.x - x, leaf.y - y) / leaf.radius))).toBeLessThan(1);
    }
  });

  it('窗口窄了，叶子也不压着左上角那几句（说明占到 362、三步占到 272 宽，底下到 156）', () => {
    for (const size of Object.values(SIZES)) {
      // 窄窗口里那几句往下让了 18，顶上留给后台没开时的那一行
      const down = size.width <= 760 ? 18 : 0;
      for (const leaf of saplingOf(size, heapsOf([12], [72])).leaves) {
        const [left, top] = [leaf.x - leaf.radius, leaf.y - leaf.radius * 1.1 - down];
        expect(left > 362 || top > 43).toBe(true);
        expect(left > 272 || top > 156).toBe(true);
      }
    }
  });

  it('一条都没收过：没有点，照样是一棵树，从框后面长出来（防：树干悬在半空）', () => {
    const grown = saplingOf(DESK, []);
    expect(grown.soil.dots).toEqual([]);
    expect(grown.lines.length).toBeGreaterThan(40);
    for (const line of grown.lines) {
      expect(line.heap).toBe(NO_HEAP);
      expect([...line.path].every(Number.isFinite)).toBe(true);
      const [x, y] = startOf(line);
      expect(y).toBeGreaterThan(grown.stone.top);
      expect(y).toBeLessThan(grown.stone.top + grown.stone.height);
      expect(Math.abs(x - grown.cx)).toBeLessThan(grown.stone.half);
    }
  });
});
