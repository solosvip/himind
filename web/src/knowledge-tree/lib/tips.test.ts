import { describe, expect, it } from 'vitest';
import { growTree } from './grow';
import { SINCE, testTree } from './testTree';
import { tipsOf } from './tips';

const measure = (text: string, size: number) => [...text].length * size;
const size = { width: 1440, height: 900 };
const every = growTree(testTree({ trunks: [2, 2], topics: [3] }), size, measure, SINCE);

describe('线从哪片叶子起', () => {
  it('落在那个主题自己的叶子上，先后照找到的（防：第二个主题的线连到第一片叶子）', () => {
    const [a, b] = [every.stems[0]!, every.stems.at(-1)!].map((stem) => ({ stem, leaf: stem.leaves[0]! }));
    const tips = tipsOf(every, [[b!.leaf.target.id], [a!.leaf.target.id]]);
    for (const [tip, { stem, leaf }] of [[tips[0], b!], [tips[1], a!]] as const) {
      expect(Math.abs(tip![0] - stem.x)).toBeLessThan(leaf.radius * 1.5);
      expect(tip![1]).toBeLessThanOrEqual(stem.y - leaf.up);
      expect(tip![1]).toBeGreaterThan(stem.y - leaf.up - leaf.radius * 1.5);
    }
  });

  it('树上没有的主题照上面那一层找；一层都没有的不引线（防：线连到不相干的叶子上）', () => {
    const branch = every.stems[0]!.target.id;
    const [known, unknown] = tipsOf(every, [['n-没有', branch], ['n-没有', 'n-也没有']]);
    expect(known).not.toBeNull();
    expect(unknown).toBeNull();
  });
});
