import { describe, expect, it } from 'vitest';
import type { Ink } from '../../strands';
import { growTree } from './grow';
import { litScene, litSpots, spotsFor } from './lit';
import { inksFrom, pictureOf } from './picture';
import { SINCE, TODAY, testTree } from './testTree';

const measure = (text: string, size: number) => [...text].length * size;
const grown = growTree(testTree({ trunks: [3, 3, 3], topics: [8], heaps: 4 }), { width: 1440, height: 900 }, measure, SINCE);
const scene = pictureOf(grown, inksFrom(() => '#26332b'), TODAY);
// 主题超过六十个，一根茎才是一个分支、一片叶子一个主题
const many = grown.stems.find((stem) => !stem.single && stem.leaves.length > 3)!;
const LIT: Ink = [127, 189, 46];
const lit = (strand: { ink: Ink }) => strand.ink === LIT;

describe('停在一根茎上', () => {
  it('指着一片叶子：只有它的线换亮色，而且画在最上头（防：整根茎都亮、看不出指的是哪片）', () => {
    const leaf = many.leaves[1]!;
    const out = litScene(scene, grown, { stem: many.key, leaf: leaf.key }, LIT);
    const own = grown.strands.filter((strand) => strand.leaf === leaf.key).length;
    expect(out.strands.filter(lit)).toHaveLength(own);
    expect(out.strands.slice(-own).every(lit)).toBe(true);
    expect(out.strands).toHaveLength(scene.strands.length);
  });
  it('停在名字上：整根茎的线都亮；别的茎的线、叶子都退下去', () => {
    const out = litScene(scene, grown, { stem: many.key, leaf: null }, LIT);
    const own = grown.strands.filter((strand) => strand.stem === many.key);
    expect(out.strands.filter(lit)).toHaveLength(own.length);
    const before = new Map(scene.strands.map((strand) => [strand.key, strand.alpha]));
    for (const strand of out.strands.filter((one) => !lit(one))) expect(strand.alpha).toBeLessThan(before.get(strand.key)!);
    const keys = new Set(many.leaves.map((leaf) => leaf.key));
    for (const leaf of out.leaves) expect(leaf.alpha).toBe(keys.has(leaf.key) ? 1 : 0.26);
  });
  it('没有这根茎（树刚换过）：原样画', () => {
    expect(litScene(scene, grown, { stem: '没有', leaf: null }, LIT)).toBe(scene);
  });
});

describe('最近更新点亮几处', () => {
  const [first, second] = [grown.stems[0]!, grown.stems.at(-1)!];

  it('两根茎各一处：两边的线都亮，别的退下去（防：只亮得出一处）', () => {
    const out = litSpots(scene, grown, [{ stem: first.key, leaf: null }, { stem: second.key, leaf: null }], LIT);
    const own = grown.strands.filter((strand) => strand.stem === first.key || strand.stem === second.key);
    expect(out.strands.filter(lit)).toHaveLength(own.length);
    expect(out.leaves.filter((leaf) => [...first.leaves, ...second.leaves].some((one) => one.key === leaf.key)).every((leaf) => leaf.alpha === 1)).toBe(true);
  });
  it('树上没单独画出来的主题，亮它上面那一层；一层都找不到就什么也不动（防：点了一回树没反应，或整棵树全暗）', () => {
    const trunk = grown.plan.trunks[0]!;
    const under = grown.stems.filter((stem) => stem.trunk === 0).map((stem) => ({ stem: stem.key, leaf: null }));
    expect(spotsFor(grown, [['没画出来的主题', trunk.id]])).toEqual(under);
    expect(spotsFor(grown, [['没画出来的主题']])).toEqual([]);
    expect(litSpots(scene, grown, [], LIT)).toBe(scene);
  });
});
