import { expect, it, vi } from 'vitest';
import { growTree } from './grow';
import { grownTree } from './kept';
import { SINCE, testTree, TODAY } from './testTree';

const size = { width: 1144, height: 884 };
const ruler = () => vi.fn((text: string, px: number) => text.length * px);

it('走进去再走回来：还用上一回排好的那棵，一个字都不重量（防：走回整棵树那一下卡）', () => {
  const tree = testTree({ trunks: [3, 2], topics: [4] });
  const first = grownTree(tree, size, ruler(), SINCE);
  const measure = ruler();
  expect(grownTree(tree, { ...size }, measure, SINCE)).toBe(first);
  expect(measure).not.toHaveBeenCalled();
});

it('数据变了、窗口变了：重新排，和从头排的一样（防：归进来一条，树还是老样子；窗口拖窄了，字伸到外面）', () => {
  grownTree(testTree({ trunks: [3, 2], topics: [4] }), size, ruler(), SINCE);
  const next = testTree({ trunks: [3, 2], topics: [4], seed: 9 });
  expect(grownTree(next, size, ruler(), SINCE)).toEqual(growTree(next, size, ruler(), SINCE));
  for (const shown of [{ ...size, width: 800 }, { ...size, height: 640 }]) {
    expect(grownTree(next, shown, ruler(), SINCE)).toEqual(growTree(next, shown, ruler(), SINCE));
  }
});

it('时候往后走：几片亮着的叶子该暗了就重新排，一片都不变就照旧（防：开着过了几天，上周的还亮着）', () => {
  const tree = testTree({ trunks: [3, 2], topics: [4] });
  const first = grownTree(tree, size, ruler(), SINCE);
  expect(grownTree(tree, size, ruler(), '2026-12-20T16:00:01Z')).toBe(first);
  const later = grownTree(tree, size, ruler(), TODAY);
  expect(later).not.toEqual(first);
  expect(later).toEqual(growTree(tree, size, ruler(), TODAY));
});
