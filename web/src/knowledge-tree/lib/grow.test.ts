import { describe, expect, it } from 'vitest';
import { pointOn, POINTS } from '../../strands';
import { growTree, stoneOf, type Grown } from './grow';
import { NO_HEAP } from './plan';
import { SINCE, testTree, type TreeSpec } from './testTree';

/** 照「一个汉字一个字号宽、字母半个」量：真浏览器里量出来差不多 */
const measure = (text: string, size: number) => [...text].reduce((sum, c) => sum + (c > '\u00ff' ? size : size * 0.55), 0);

const DESK = { width: 1440, height: 900 };
const grow = (spec: TreeSpec, box = DESK) => growTree(testTree(spec), box, measure, SINCE);

const SPECS: Record<string, TreeSpec> = {
  只有几个主题: { trunks: [2, 2], topics: [2, 1], heaps: 4 },
  几十个主题: { trunks: [3, 3, 2], topics: [6, 4, 8], heaps: 6 },
  分支里挤: { trunks: [4, 4, 4], topics: [18], twigs: 4, items: 9, heaps: 8 },
  主题太多只给数: { trunks: [5, 6, 5], topics: [40], unlisted: true, items: 12, heaps: 8, grain: 'month' },
};

const numbers = (out: Grown) => [
  ...out.strands.flatMap((strand) => [...strand.path]),
  ...out.stems.flatMap((stem) => [stem.x, stem.y, stem.nameY]),
  ...out.soil.dots.flatMap((dot) => [dot.x, dot.y]),
];

interface Span {
  left: number;
  right: number;
  top: number;
  bottom: number;
}
const overlap = (a: Span, b: Span) => a.left < b.right - 0.01 && b.left < a.right - 0.01 && a.top < b.bottom - 0.01 && b.top < a.bottom - 0.01;

/** 竖着写的那些名字各占哪一块 */
const names = (out: Grown): Span[] => [
  ...out.stems.filter((stem) => stem.says).map((stem) => ({
    left: stem.x - out.nameSize * 0.56, right: stem.x + out.nameSize * 0.56, top: stem.nameY - stem.length, bottom: stem.nameY,
  })),
  ...out.trunkNames.map((name) => ({ left: name.x - out.trunkSize * 0.56, right: name.x + out.trunkSize * 0.56, top: name.top, bottom: name.bottom })),
];

describe.each(Object.entries(SPECS))('%s', (_label, spec) => {
  const out = grow(spec);

  it('窗口里摆得下：每个数都算得出来，线都是 POINTS 个点', () => {
    expect(out.width).toBe(DESK.width);
    expect(out.strands.every((strand) => strand.path.length === POINTS * 2)).toBe(true);
    expect(numbers(out).every(Number.isFinite)).toBe(true);
  });

  it('线够得到叶子：一片叶子一个主题的，每片至少一根；一根茎一个主题的，长到最顶上那片。一屏几百根', () => {
    const leaves = out.stems.flatMap((stem) => stem.leaves);
    const grown = new Set(out.strands.map((strand) => strand.leaf));
    const top = (stem: (typeof out.stems)[number]) => stem.leaves.reduce((high, leaf) => (leaf.up > high.up ? leaf : high));
    const must = out.stems.flatMap((stem) => (stem.single ? [top(stem)] : stem.leaves));
    expect(must.filter((leaf) => !grown.has(leaf.key))).toEqual([]);
    expect(out.strands.length).toBeLessThanOrEqual(Math.max(700, leaves.length * 2));
  });

  it('线从土里的点长上来，长到叶子底下', () => {
    const dots = new Map(out.soil.dots.map((dot) => [dot.key, dot]));
    const stems = new Map(out.stems.map((stem) => [stem.key, stem]));
    for (const strand of out.strands) {
      const [first, last] = [[strand.path[0]!, strand.path[1]!], [strand.path.at(-2)!, strand.path.at(-1)!]];
      const stem = stems.get(strand.stem)!;
      expect(last[0]).toBeCloseTo(stem.x, 5);
      if (strand.heap === NO_HEAP) continue;
      const dot = dots.get(strand.dot!)!;
      expect(dot.heap).toBe(strand.heap);
      expect(first).toEqual([dot.x, dot.y]);
    }
  });

  it('名字谁也不压谁，都在画布里', () => {
    const spans = names(out);
    for (let i = 0; i < spans.length; i++) {
      expect(spans[i]!.left).toBeGreaterThanOrEqual(0);
      expect(spans[i]!.right).toBeLessThanOrEqual(out.width);
      expect(spans[i]!.top).toBeGreaterThanOrEqual(0);
      for (let j = i + 1; j < spans.length; j++) expect(overlap(spans[i]!, spans[j]!), `${i} 压着 ${j}`).toBe(false);
    }
  });

  it('主干的名字底下不穿线', () => {
    for (const name of out.trunkNames) {
      const span = { left: name.x - out.trunkSize * 0.5, right: name.x + out.trunkSize * 0.5, top: name.top, bottom: name.bottom };
      for (const strand of out.strands) {
        for (let i = 7; i < 14; i++) {
          for (let q = 0; q < 8; q++) {
            const [x, y] = pointOn(strand.path, i, q / 8);
            expect(x > span.left && x < span.right && y > span.top && y < span.bottom).toBe(false);
          }
        }
      }
    }
  });
});

describe('窗口窄', () => {
  const out = grow(SPECS.分支里挤!, { width: 520, height: 400 });

  it('摆不下就放宽画布左右滚，不把名字压在一起', () => {
    expect(out.width).toBeGreaterThanOrEqual(520);
    expect(numbers(out).every(Number.isFinite)).toBe(true);
    const spans = names(out);
    for (let i = 0; i < spans.length; i++) for (let j = i + 1; j < spans.length; j++) expect(overlap(spans[i]!, spans[j]!)).toBe(false);
  });
});

describe('窗口矮', () => {
  const out = grow(SPECS.几十个主题!, { width: 1100, height: 330 });

  it('树不跟着压扁：矮到装不下就保住最低高度，页面上下滚', () => {
    expect(out.height).toBeGreaterThan(330);
    for (const stem of out.stems) {
      expect(stem.nameY).toBeGreaterThan(0);
      expect(stem.y).toBeLessThan(out.height);
    }
    for (const name of out.trunkNames) expect(name.top).toBeGreaterThanOrEqual(0);
  });
});

describe('四周的说明', () => {
  it('留着全套的时候，左上角那一块里没有任何名字和叶子；排进去了就收起来（防：大树的长名字钻到说明底下）', () => {
    for (const [name, spec] of Object.entries(SPECS)) {
      for (const box of [DESK, { width: 820, height: 630 }]) {
        const out = grow(spec, box);
        if (out.around.intro !== 'full') continue;
        const tops = [
          ...out.trunkNames.map((one) => ({ x: one.x, top: one.top })),
          ...out.stems.map((stem) => ({ x: stem.x, top: stem.says ? stem.nameY - stem.length : stem.y - stem.tall })),
        ];
        expect(tops.filter((one) => one.x < 364 && one.top < 186), `${name} ${box.width}`).toEqual([]);
      }
    }
  });
});

describe('底下那个框', () => {
  it('页面自己放的框，和树底下留的空当是同一处（防：根从框上压过去）', () => {
    const { cx, stone } = grow(SPECS.几十个主题!);
    expect(stoneOf(DESK)).toEqual({ cx, stone });
  });

  it('窗口比树最矮的还矮：框还在窗口里', () => {
    const { stone } = stoneOf({ width: 900, height: 400 });
    expect(stone.top).toBeGreaterThan(200);
    expect(stone.top + stone.height).toBeLessThan(400);
  });

  it('小树苗那页站的是写着下一步的框，空当大一点，两个底边差不多齐', () => {
    const [bar, next] = [stoneOf(DESK).stone, stoneOf(DESK, undefined, true).stone];
    expect(next.half).toBeGreaterThan(bar.half);
    expect(Math.abs(next.top + next.height - (bar.top + bar.height))).toBeLessThanOrEqual(4);
  });
});

describe('两回排出来一样', () => {
  it('同一棵树、同一个窗口，每根线的位置不变（停下来那一刻不跳）', () => {
    const [a, b] = [grow(SPECS.几十个主题!), grow(SPECS.几十个主题!)];
    expect(numbers(a)).toEqual(numbers(b));
  });
});
