// GitHub 首页一页（全部、一个分类、尚未归类）的数据（GitHub这条线第 11 张）：照这一页的分类、筛选从 homeData 那一份里挑、分堆。
// 对外就是一张列表（ItemsFeed）：选中、多选、标记、废纸篓都照旧用；墙和输入框要的多几样在 view 里。
import type { Filter, Item, Shell } from '../../bridge';
import type { FeedState, ItemsFeed } from '../../item-list';
import { deriveHome, type HomeQuery, type HomeView } from './derive';
import { homeData, type HomeData, type HomeState } from './homeData';

export interface HomeScope {
  category?: number | 'none';
  filter?: Filter;
}

export interface HomeFeed extends ItemsFeed {
  readonly data: HomeData;
  readonly scope: HomeScope;
  view(): HomeView;
  /** 放宽一样条件（换掉要找的话、时间，或者不限分类）会有几个；空着时逐个试给人看 */
  relaxed(change: Partial<HomeQuery> & { anyCategory?: boolean }): number;
}

export const isHomeFeed = (feed: ItemsFeed): feed is HomeFeed => 'view' in feed;

export function createHomeFeed(shell: Shell, scope: HomeScope): HomeFeed {
  const data = homeData(shell);
  const { shared } = data.core;
  const { filter } = scope;
  /** 在这张「未读」「星标」里露过面的：标了读过、去掉星标，换走之前先留着 */
  const kept = new Set<number>();
  let last: { feed: FeedState; home: HomeState; day: string; view: HomeView; shown: FeedState } | null = null;

  function look() {
    const feed = data.core.state, home = data.state, today = new Date(), day = today.toDateString();
    if (last?.feed === feed && last.home === home && last.day === day) return last;
    const { facts, categories, query, similar } = home;
    if (filter) for (const item of feed.items) if (filter === 'unread' ? !item.read : item.starred) kept.add(item.id);
    const view = deriveHome({ items: feed.items, facts, categories, find: data.find, query, similar, category: scope.category, filter, kept, today });
    const shown = { ...feed, items: view.items, total: view.items.length };
    last = { feed, home, day, view, shown };
    return last;
  }

  const shows = (id: number) => look().shown.items.some((item) => item.id === id);
  return {
    data,
    scope,
    view: () => look().view,
    relaxed({ anyCategory, ...change }) {
      const { facts, categories, query, similar } = data.state;
      const { items } = data.core.state;
      const asked = { items, facts, categories, find: data.find, query: { ...query, ...change }, similar: { ...similar, ids: [] }, filter, kept };
      const view = deriveHome({ ...asked, today: new Date(), category: anyCategory ? undefined : scope.category });
      return view.groups.reduce((sum, group) => sum + group.items.length, 0);
    },
    ...shared,
    start: data.start,
    stop: data.stop,
    subscribe: data.subscribe,
    snapshot: () => look().shown,
    // 全装着：看到哪都不用接着装；右边没有时间轴
    viewing() {},
    goTo: (id) => Promise.resolve(shows(id)),
    goToTime: () => Promise.resolve(null),
    cancel() {},
    drop(ids) {
      const { state, leaving } = data.core;
      const gone = new Set(ids);
      for (const id of ids) leaving.delete(id);
      const items = state.items.filter((item: Item) => !gone.has(item.id));
      data.core.set({ ...state, items, total: items.length, held: state.held && gone.has(state.held.id) ? null : undefined });
    },
  };
}
