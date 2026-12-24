// 一条收藏的新旧分四档（0 最老、3 最近），和知识树叶子同一套分法：知识点和条目页的线照它定深浅、粗细。
import { leafTier, sinceOf } from '../../knowledge-tree';

export function ageOf(savedAt: string, now = Date.now()): 0 | 1 | 2 | 3 {
  return leafTier({ fresh: savedAt >= sinceOf(new Date(now).toISOString()), updatedAt: savedAt }, now);
}
