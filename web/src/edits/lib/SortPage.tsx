// 归过一遍类的一批，分四格：归好的一类一组（先列三条，点了看全部），新建的是一面图墙，放错的写从哪儿挪到哪儿，拿不准的点一下放进哪一类。
// 撤了的留在原处变淡，还能再改一次。正在归的看完一趟长出几条，先来的在前，不插到上面去。
import { useLayoutEffect, useMemo, useRef, useSyncExternalStore } from 'react';
import type { EditBatch, EditRow } from '../../bridge';
import { scrollParent, useContextMenu } from '../../parts';
import type { EditView } from './editFeed';
import { Lead } from './Lead';
import { light } from './light';
import { MadeWall } from './MadeWall';
import type { EditPageProps, RowProps } from './props';
import { countsOf, leadText, sortedOf, spotOf, tabsOf } from './readEdits';
import { AskRow, ShortRow, WrongRow } from './rows';
import { ShelfGroup } from './ShelfGroup';
import { shelvesOf } from './shelves';

type SortPageProps = Pick<EditPageProps, 'feed' | 'categories' | 'opened' | 'onOpen' | 'onMenu'> & { batch: EditBatch; view: EditView };

export function SortPage({ feed, batch, view, categories, opened, onOpen, onMenu }: SortPageProps) {
  const shelves = useMemo(() => shelvesOf(categories), [categories]), page = useRef<HTMLDivElement>(null), live = feed.live();
  const sorted = useMemo(() => sortedOf(batch, live ? undefined : shelves.order), [batch, live, shelves]);
  const running = batch.state === 'running', counts = countsOf(sorted), tabs = tabsOf(batch, counts), tab = tabs.includes(view.tab) ? view.tab : tabs[0]!;

  // 换一格从头看
  const seen = useRef(tab);
  useLayoutEffect(() => {
    if (seen.current === tab) return;
    seen.current = tab;
    scrollParent(page.current!)?.scrollTo({ top: 0 });
  }, [tab]);

  // 照标注改好了：换了格子的跟过去，收着的那一组打开，摆好了再亮
  const met = useSyncExternalStore(feed.met.subscribe, feed.met.get);
  useLayoutEffect(() => {
    if (!met.length) return;
    const spots = met.flatMap((row) => spotOf(sorted, row, view.open) ?? []), [spot] = spots, shut = spots.flatMap((one) => one.shut ?? []);
    if (spot && (spot.tab !== tab || shut.length)) return feed.view.set({ tab: spot.tab, open: new Set([...view.open, ...shut]) });
    light(met);
    feed.met.set([]);
  }, [feed, met, sorted, tab, view]);

  useLayoutEffect(() => {
    feed.reveal = (id) => page.current?.querySelector(`[data-edit-item="${id}"]`)?.scrollIntoView({ block: 'nearest' });
    return () => void (feed.reveal = null);
  }, [feed]);
  const menu = useContextMenu((at, _, target) => {
    const row = target.closest<HTMLElement>('[data-edit-item]'), item = row && feed.item(Number(row.dataset.editItem));
    if (item) onMenu(item, at, row);
  }, (target) => target.closest('[data-edit-item]') !== null);

  /** 收藏已经彻底删掉的不列 */
  const rowsOf = (rows: readonly EditRow[]) =>
    rows.flatMap((row): (RowProps & { key: number })[] => {
      const item = feed.item(row.item!);
      return item ? [{ key: row.id, feed, row, item, selected: item.id === opened, onOpen }] : [];
    });
  const bones = running && !counts[tab] && <div className="ed-wait" aria-hidden="true"><i /><i /><i /></div>;
  return (
    <div className="ed" ref={page} data-tab={tab} {...menu}>
      <Lead {...{ feed, batch }}>{leadText(batch, tab, sorted)}</Lead>
      <div className="ed-tab" key={tab}>
        {tab === 'fit' && sorted.fit.map((shelf) => (
          <ShelfGroup key={shelf.key} {...{ feed, shelf }} look={shelves.look(shelf.place)} open={view.open.has(shelf.key)}>
            {rowsOf(shelf.rows).map(({ key, ...one }) => <ShortRow key={key} {...one} shelves={shelves} />)}
          </ShelfGroup>
        ))}
        {tab === 'made' && sorted.made.map((shelf) => (
          <MadeWall key={shelf.key} {...{ feed, shelf, running }} look={shelves.look(shelf.place)} rows={rowsOf(shelf.rows)} />
        ))}
        {tab === 'wrong' && ([['ai', null], ['mine', '你自己放的']] as const).map(([who, name]) => sorted.wrong[who].length > 0 && (
          <section key={who}>
            {name && <h2 className="ed-h">{name}</h2>}
            <ul className="ed-list">{rowsOf(sorted.wrong[who]).map(({ key, ...one }) => <WrongRow key={key} {...one} shelves={shelves} />)}</ul>
          </section>
        ))}
        {tab === 'ask' && sorted.ask.length > 0 && (
          <ul className="ed-list">{rowsOf(sorted.ask).map(({ key, ...one }) => <AskRow key={key} {...one} {...{ shelves, categories, running }} />)}</ul>
        )}
      </div>
      {bones}
    </div>
  );
}
