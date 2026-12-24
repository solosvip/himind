import { describe, expect, it } from 'vitest';
import { growTree } from './grow';
import { inksFrom, pictureOf } from './picture';
import { pickLines, popOf, recentScene } from './recentLight';
import { tuftOf } from './seat';
import { SINCE, testTree, TODAY } from './testTree';

const measure = (text: string, size: number) => [...text].length * size;
const grown = growTree(testTree({ trunks: [3, 3, 3], topics: [8], heaps: 4 }), { width: 1440, height: 900 }, measure, SINCE);
/** 有线从那一组长出来的一片叶子 */
const strand = grown.strands.find((one) => one.dot !== null)!;
const day = grown.soil.tufts.find((tuft) => tuft.heap === strand.heap)!.start;
const spot = { stem: strand.stem, leaf: strand.leaf };

describe('最近更新点中一回只亮它自己的线', () => {
  it('每个动到的地方挑一根，从收进来那天那一组出来（防：整片主题的线全亮成一大股）', () => {
    const picked = pickLines(grown, [spot], day, 'r1');
    expect(picked.strands.size).toBe(1);
    const [key] = [...picked.strands];
    const chosen = grown.strands.find((one) => one.key === key)!;
    expect([chosen.stem, chosen.heap]).toEqual([strand.stem, tuftOf(grown.soil, day)!.heap]);
    expect([...picked.dots]).toEqual([chosen.dot]);
    expect([...picked.leaves]).toEqual([chosen.leaf]);
  });

  it('一根茎就是一个主题时，几片叶子一起亮（防：只亮一片，看着像补的正好是那一面）', () => {
    const few = growTree(testTree({ trunks: [2, 2], topics: [2], heaps: 4 }), { width: 1440, height: 900 }, measure, SINCE);
    const stem = few.stems.find((one) => one.leaves.length > 1)!;
    const from = few.strands.find((one) => one.stem === stem.key && one.dot !== null)!;
    const start = few.soil.tufts.find((tuft) => tuft.heap === from.heap)!.start;
    const picked = pickLines(few, [{ stem: stem.key, leaf: null }], start, 'r1');
    expect(picked.strands.size).toBe(1);
    expect([...picked.leaves].sort()).toEqual(stem.leaves.map((leaf) => leaf.key).sort());
  });

  it('同一回每次挑中同一根（防：窗口一动换了一根）', () => {
    expect(pickLines(grown, [spot], day, 'r1')).toEqual(pickLines(grown, [spot], day, 'r1'));
  });

  it('没有收藏的那一回（自己改的）只亮叶子，不亮线', () => {
    const picked = pickLines(grown, [spot], undefined, 'r2');
    expect([picked.strands.size, picked.dots.size]).toEqual([0, 0]);
    expect(picked.leaves.size).toBeGreaterThan(0);
  });

  it('没动到的线、叶子、点退得很淡，动到的照常亮（防：整棵树一样亮，看不出这一条长到了哪）', () => {
    const inks = inksFrom((token) => (token === 'c-kb-ink' ? '#26332B' : '#74AB3C'));
    const picked = pickLines(grown, [spot], day, 'r1');
    const { base, lit } = recentScene(pictureOf(grown, inks, TODAY), picked, inks);
    const most = (all: readonly { alpha: number }[]) => Math.max(...all.map((one) => one.alpha));
    expect(most(base.strands)).toBeLessThanOrEqual(0.15);
    expect(most(base.leaves)).toBeLessThanOrEqual(0.25);
    expect(most(base.dots.filter((dot) => !picked.dots.has(dot.key)))).toBeLessThanOrEqual(0.6);
    expect(base.strands.some((strand) => picked.strands.has(strand.key))).toBe(false);
    expect([...lit.strands, ...lit.leaves].map((one) => one.alpha)).toEqual([1, 1]);
  });

  it('叶子等线长到才亮；没有线要长的马上亮；早就亮着的不熄了再亮（防：找到的换上一批时叶子闪一下）', () => {
    const at = (t: number, lines: boolean, kept = false) => popOf(t, { lines, kept });
    expect([at(0.5, true), at(1, true)]).toEqual([0, 1]);
    expect(at(0.3, false)).toBe(1);
    expect([at(0, true, true), at(0, false, true)]).toEqual([1, 1]);
  });
});
