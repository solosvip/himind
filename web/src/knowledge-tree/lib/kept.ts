// 整棵树排一回要把几十种摆法各试一遍。走进去再走回来，数据、窗口大小、哪几片算最近更新都没变：还用上一回排好的那棵。
import type { KnowledgeTree } from '../../bridge';
import type { Measure } from './arrange';
import { growTree, type Grown, type Size } from './grow';

let last: { tree: KnowledgeTree; shown: Size; since: string; grown: Grown } | null = null;

/** 从那时算起和从现在算起，是同样几片叶子算最近更新 */
const sameFresh = (grown: Grown, a: string, b: string) =>
  grown.plan.stems.every((stem) => stem.leaves.every(({ updatedAt }) => updatedAt >= a === updatedAt >= b));

export function grownTree(tree: KnowledgeTree, shown: Size, measure: Measure, since: string): Grown {
  const same = last?.tree === tree && last.shown.width === shown.width && last.shown.height === shown.height;
  if (same && sameFresh(last!.grown, last!.since, since)) return last!.grown;
  last = { tree, shown, since, grown: growTree(tree, shown, measure, since) };
  return last.grown;
}
