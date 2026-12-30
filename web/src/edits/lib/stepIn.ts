// 开着一条时换着看上一条、下一条：照页上现在摆着的先后（归过类的是这一格里露着的，点名改的是整张单子）。到头了是 null。
import type { Category, Item } from '../../bridge';
import type { EditFeed } from './editFeed';
import { countsOf, shownIn, sortedOf, tabsOf } from './readEdits';
import { shelvesOf } from './shelves';

export function stepIn(feed: EditFeed, categories: readonly Category[], from: number, way: 1 | -1): Item | null {
  const batch = feed.batch(), { tab, open } = feed.view.get();
  if (!batch) return null;
  let ids = feed.snapshot().items.map((one) => one.id);
  if (batch.kind === 'sort') {
    const sorted = sortedOf(batch, feed.live() ? undefined : shelvesOf(categories).order), tabs = tabsOf(batch, countsOf(sorted));
    ids = shownIn(sorted, tabs.includes(tab) ? tab : tabs[0]!, open).filter((id) => feed.item(id));
  }
  const at = ids.indexOf(from), to = at < 0 ? 0 : at + way;
  return (ids[to] !== undefined && feed.item(ids[to])) || null;
}
