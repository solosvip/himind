// 列表的数据选哪一种（搜索第 05 张）：按意思搜、写了字的是后台排好的一串（rankedFeed.ts），别的都按时间一段段装（itemsFeed.ts）。两种对外一样。
// 全部来源一起搜（搜索第 08 张）：问后台时不带来源。
import type { Shell } from '../../bridge';
import { askedSource } from '../../sources';
import { createTimeFeed, ranked, type FeedScope, type ItemsFeed } from './itemsFeed';
import { createRankedFeed } from './rankedFeed';

export function createFeed(shell: Shell, source: string, scope: FeedScope = {}): ItemsFeed {
  const asked = askedSource(source);
  return ranked(scope) ? createRankedFeed(shell, asked, scope) : createTimeFeed(shell, asked, scope);
}
