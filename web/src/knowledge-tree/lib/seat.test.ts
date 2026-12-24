import { describe, expect, it } from 'vitest';
import { growTree } from './grow';
import { brightOf } from './lit';
import { seatOf } from './seat';
import { SINCE, testTree } from './testTree';

const measure = (text: string, size: number) => [...text].length * size;
const grown = growTree(testTree({ trunks: [3, 3, 3], topics: [8], heaps: 4 }), { width: 1440, height: 900 }, measure, SINCE);
const { tufts, dots } = grown.soil;
const at = (spot: { x: number; y: number } | null) => dots.find((dot) => dot.x === spot?.x && dot.y === spot.y);

describe('最近更新那根线落在土里哪一点', () => {
  it('照收进来那天落进那一组（防：落到别的月份上）', () => {
    for (const tuft of tufts) expect(at(seatOf(grown, [], tuft.start))?.heap).toBe(tuft.heap);
    expect(at(seatOf(grown, [], '1999-01-01'))?.heap).toBe(tufts[0]!.heap);
    expect(at(seatOf(grown, [], '2999-01-01'))?.heap).toBe(tufts.at(-1)!.heap);
  });

  it('那一组里有亮着的线的点就落在它上面（防：线和亮着的那几根对不上）', () => {
    const spots = [{ stem: grown.stems[0]!.key, leaf: null }];
    const lit = new Set(brightOf(grown, spots).bright.map((strand) => strand.dot));
    const tuft = tufts.find((one) => dots.some((dot) => dot.heap === one.heap && lit.has(dot.key)))!;
    expect(lit.has(at(seatOf(grown, spots, tuft.start))!.key)).toBe(true);
  });
});
