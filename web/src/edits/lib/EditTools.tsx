// 工具栏右边：归过类的一批换着看几格，后面是各几条。点名改的不分格，没有这一组。
import { Segmented } from '../../parts';
import type { EditFeed } from './editFeed';
import { countsOf, sortedOf, tabsOf, type Tab } from './readEdits';
import { useEdit } from './useEdit';

const NAMES: Record<Tab, string> = { fit: '归好的', made: '新建的', wrong: '放错的', ask: '拿不准' };

export function EditTools({ feed }: { feed: EditFeed }) {
  const { batch, view } = useEdit(feed);
  if (batch?.kind !== 'sort') return null;
  const counts = countsOf(sortedOf(batch)), tabs = tabsOf(batch, counts);
  if (tabs.length < 2) return null;
  return (
    <Segmented className="ed-tabs" label="看哪几条" value={tabs.includes(view.tab) ? view.tab : tabs[0]!}
      options={tabs.map((value) => ({ value, label: NAMES[value], count: counts[value] }))} onChange={(tab) => feed.view.set({ ...view, tab })} />
  );
}
