// 主题页左边那束线（第 03、12 张知识库工单）：一个来源一根，从名字出发、到它讲到的那几节分出去、末端停在正文左边。
import { expect, test } from 'vitest';
import { POINTS } from '../../strands';
import { vineScene } from './vine';

const inks = { line: [0, 0, 0], lit: [1, 1, 1], leaf: [2, 2, 2], leafLit: [3, 3, 3], red: [4, 4, 4] } as unknown as Parameters<typeof vineScene>[5];
const sources = [
  { key: 'a', x: 190, y: 120, site: false, facets: ['f1', 'f2'] },
  { key: 'b', x: 190, y: 146, site: false, facets: ['f2'] },
  { key: 'site-1', x: 190, y: 200, site: true, facets: ['f1', '没有的那一节'] },
  { key: 'site-2', x: 190, y: 226, site: true, facets: ['f1'] },
];
const facets = [
  { id: 'f1', y: 320, claims: 2 },
  { id: 'f2', y: 520, claims: 9 },
];
const NONE = new Set<string>();
/** 竖着那一段在哪 */
const trunk = (path: ArrayLike<number>) => path[(POINTS - 1) * 2 - 10];

test('讲到几节就分几个岔，起点在名字右边、终点停在正文左边（防：线压到字上）', () => {
  const scene = vineScene(sources, facets, 340, NONE, NONE, inks);
  expect(scene.strands.map((one) => one.key)).toEqual(['a|f1', 'a|f2', 'b|f2']);
  for (const strand of scene.strands) {
    expect(strand.path).toHaveLength(POINTS * 2);
    expect(strand.path[0]).toBe(196);
    expect(strand.path[POINTS * 2 - 2]).toBe(315);
    for (let i = 0; i < POINTS; i++) expect(strand.path[i * 2]!).toBeLessThanOrEqual(315);
  }
  expect(scene.leaves.map((leaf) => [leaf.y, leaf.x])).toEqual([[320, 315], [520, 315]]);
  expect(scene.leaves[1]!.radius).toBeGreaterThan(scene.leaves[0]!.radius);
});

test('同一个来源的几个岔走在一根上，靠上的来源走在右边（防：线的多少成了来源乘节数，挤成一条带子；拐弯处互相穿过）', () => {
  const [first, second, other] = vineScene(sources, facets, 340, NONE, NONE, inks).strands;
  expect(trunk(first!.path)).toBe(trunk(second!.path));
  expect(first!.stem).toBe(second!.stem);
  expect(first!.order).toBe(second!.order);
  expect(trunk(other!.path)).toBeLessThan(trunk(first!.path)!);
  expect(other!.stem).not.toBe(first!.stem);
});

test('点中一句：只亮撑它的来源到那一节的那一段，画在最上面（防：一点亮一大把，看不出从哪来）', () => {
  const scene = vineScene(sources, facets, 340, new Set(['a']), new Set(['f2']), inks);
  expect(scene.strands.filter((one) => one.ink === inks.lit).map((one) => one.key)).toEqual(['a|f2']);
  expect(scene.strands.at(-1)!.key).toBe('a|f2');
});

test('一步步看：这一条讲到的几节一起亮，别的来源不亮（防：只亮得了一节，看不出这一条带来的在哪几处）', () => {
  const lit = vineScene(sources, facets, 340, new Set(['a']), new Set(['f1', 'f2']), inks).strands.filter((one) => one.ink === inks.lit);
  expect(lit.map((one) => one.key)).toEqual(['a|f1', 'a|f2']);
  expect(lit[0]!.stem).toBe(lit[1]!.stem);
});

test('查证翻过的网页平时不画线，点中的那一句用到哪几处才牵过来，汇成一根', () => {
  const lit = vineScene(sources, facets, 340, new Set(['site-1', 'site-2']), new Set(['f1']), inks).strands.filter((one) => one.ink === inks.lit);
  expect(lit.map((one) => one.key)).toEqual(['site-1|f1', 'site-2|f1']);
  expect(trunk(lit[0]!.path)).toBe(trunk(lit[1]!.path));
  expect(lit[0]!.stem).toBe(lit[1]!.stem);
});

test('来源很多：整束不宽过留给它的地方（防：线压到来源的名字上）', () => {
  const many = Array.from({ length: 20 }, (_, i) => ({ key: `k${i}`, x: 190, y: 100 + i * 26, site: false, facets: ['f2'] }));
  const xs = vineScene(many, [{ id: 'f2', y: 900, claims: 20 }], 340, NONE, NONE, inks).strands.map((one) => trunk(one.path)!);
  expect(Math.max(...xs) - Math.min(...xs)).toBeLessThanOrEqual(26);
});

test('来源多得那一束紧挨着名字：线只往右走，不往回绕（防：线头打一个个小勾）', () => {
  const many = Array.from({ length: 15 }, (_, i) => ({ key: `k${i}`, x: 267, y: 100 + i * 26, site: false, facets: ['f1', 'f2'] }));
  const { strands } = vineScene(many, facets, 340, NONE, NONE, inks);
  expect(strands).toHaveLength(30);
  for (const { path } of strands) {
    const xs = Array.from({ length: POINTS }, (_, i) => path[i * 2]!);
    expect(xs).toEqual([...xs].sort((a, b) => a - b));
  }
});

test('两头差不多高的斜着过去，不先拐弯竖着走一小截（防：差几像素时线拧成一个小疙瘩）', () => {
  const near = [{ key: 'a', x: 190, y: 300, site: false, facets: ['f1'] }];
  const [strand] = vineScene(near, [{ id: 'f1', y: 312, claims: 1 }], 340, NONE, NONE, inks).strands;
  const xs = Array.from({ length: POINTS }, (_, i) => strand!.path[i * 2]!), ys = Array.from({ length: POINTS }, (_, i) => strand!.path[i * 2 + 1]!);
  expect([xs[0], ys[0], xs.at(-1), ys.at(-1)]).toEqual([196, 300, 315, 312]);
  for (let i = 1; i < POINTS; i++) {
    expect(xs[i]!).toBeGreaterThanOrEqual(xs[i - 1]!);
    expect(ys[i]!).toBeGreaterThanOrEqual(ys[i - 1]!);
  }
});

test('要当心的那一处，叶子是红的，点没点着都红（防：有误的长着绿叶子）', () => {
  const marked = [{ ...facets[0]!, red: true }, facets[1]!];
  const leaves = (...lit: string[]) => vineScene(sources, marked, 340, new Set(['a']), new Set(lit), inks).leaves.map((leaf) => leaf.fill);
  expect(leaves()).toEqual([inks.red, inks.leaf]);
  expect(leaves('f1')).toEqual([inks.red, inks.leaf]);
  expect(leaves('f2')).toEqual([inks.red, inks.leafLit]);
});
