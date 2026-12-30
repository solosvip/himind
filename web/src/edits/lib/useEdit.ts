// 一批改动现在的样子；底子由外壳开、关（和列表的数据一样）。
import { useSyncExternalStore } from 'react';
import type { EditFeed } from './editFeed';

export function useEdit(feed: EditFeed) {
  const state = useSyncExternalStore(feed.subscribe, feed.snapshot), view = useSyncExternalStore(feed.view.subscribe, feed.view.get);
  return { batch: feed.batch(), state, view };
}
