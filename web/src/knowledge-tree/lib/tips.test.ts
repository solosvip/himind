import { describe, expect, it } from 'vitest';
import { growTree, type Grown } from './grow';
import { SINCE, testTree } from './testTree';
import { tipsOf } from './tips';

const measure = (text: string, size: number) => [...text].length * size;
const grow = (topics: number) => growTree(testTree({ trunks: [3, 3, 3], topics: [topics] }), { width: 1440, height: 900 }, measure, SINCE);

type Stem = Grown['stems'][number];
/** 这一点落在那片叶子的面上：横着不出叶子，竖着在叶柄上头、叶尖下头 */
function onLeaf(tip: readonly [x: number, y: number] | null | undefined, stem: Stem, leaf: Stem['leaves'][number]) {
  expect(tip).toBeTruthy();
  const [x, y] = tip!;
  expect(Math.abs(x - stem.x)).toBeLessThan(leaf.radius + 4);
  expect(y).toBeLessThanOrEqual(stem.y - leaf.up);
  expect(y).toBeGreaterThan(stem.y - leaf.up - leaf.radius);
}

describe('线从哪片叶子起', () => {
  it('主题不多，一个主题一根茎：从它最上面那片起，先后照找到的（防：第二个主题的线连到第一根茎上）', () => {
    const grown = grow(1);
    const [a, b] = [grown.stems[0]!, grown.stems.at(-1)!];
    expect([a.single, b.single]).toEqual([true, true]);
    const tips = tipsOf(grown, [[b.target.id], [a.target.id]]);
    onLeaf(tips[0]?.at, b, b.leaves.at(-1)!);
    onLeaf(tips[1]?.at, a, a.leaves.at(-1)!);
  });

  it('主题多了，好几个同在一根茎上：各从自己那片叶子起（防：都连到最上面那片）', () => {
    const grown = grow(8);
    const stem = grown.stems.find((one) => !one.single && one.leaves.length > 2)!;
    const tips = tipsOf(grown, stem.leaves.map((leaf) => [leaf.target.id]));
    stem.leaves.forEach((leaf, i) => onLeaf(tips[i]?.at, stem, leaf));
    expect(new Set(tips.map((tip) => tip!.at[1])).size).toBe(stem.leaves.length);
    // 都认得出长在同一根枝上
    expect(tips.map((tip) => tip!.stem)).toEqual(stem.leaves.map(() => stem.key));
  });

  it('树上没有的主题照上面那一层找；一层都没有的不引线（防：线连到不相干的叶子上）', () => {
    const grown = grow(8);
    const branch = grown.stems[0]!.target.id;
    const [known, unknown] = tipsOf(grown, [['n-没有', branch], ['n-没有', 'n-也没有']]);
    onLeaf(known?.at, grown.stems[0]!, grown.stems[0]!.leaves.at(-1)!);
    expect(unknown).toBeNull();
  });
});
