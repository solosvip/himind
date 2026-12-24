import { describe, expect, it } from 'vitest';
import { growTree } from './grow';
import { pickLines } from './recentLight';
import { tuftOf } from './seat';
import { SINCE, testTree } from './testTree';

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

  it('同一回每次挑中同一根（防：窗口一动换了一根）', () => {
    expect(pickLines(grown, [spot], day, 'r1')).toEqual(pickLines(grown, [spot], day, 'r1'));
  });

  it('没有收藏的那一回（自己改的）只亮叶子，不亮线', () => {
    const picked = pickLines(grown, [spot], undefined, 'r2');
    expect([picked.strands.size, picked.dots.size]).toEqual([0, 0]);
    expect(picked.leaves.size).toBeGreaterThan(0);
  });
});
