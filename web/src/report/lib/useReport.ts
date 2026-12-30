// 一份报告现在的样子；底子由外壳开、关（和列表的数据一样）。
import { useSyncExternalStore } from 'react';
import type { FeedState } from '../../item-list';
import type { ReportFeed } from './reportFeed';

export function useReport(feed: ReportFeed): { report: ReturnType<ReportFeed['report']>; state: FeedState } {
  const state = useSyncExternalStore(feed.subscribe, feed.snapshot);
  return { report: feed.report(), state };
}
