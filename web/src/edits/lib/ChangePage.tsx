// 点名改的一批（「给这几条标星」「把做菜的都放进新分类」）：改分类、知识库、提示词的几处写在最上面，知识库、提示词的点了去看它；
// 下面照平常的列表一条一条排，每条底下写着原来在哪、改成了什么，一处处撤得回去。
import { useEffect, useLayoutEffect, useMemo, useRef, useSyncExternalStore, type ReactNode } from 'react';
import type { EditBatch, EditPlace, EditRow, Item } from '../../bridge';
import { Icon } from '../../icons';
import { ItemList, type ItemListHandle } from '../../item-list';
import { ALL_SOURCES } from '../../sources';
import { Lead } from './Lead';
import { light } from './light';
import { NoteLine } from './NoteLine';
import type { EditPageProps } from './props';
import { changesOf, didText, isTitled, keyOf, turnsOf } from './readEdits';
import { NewTag } from './rows';
import { shelvesOf, type Shelves } from './shelves';
import { titleOf } from './titleOf';
import { Turn } from './Turn';

export function ChangePage({ feed, batch, categories, opened, onOpen, onMenu, onSpot, ...list }: EditPageProps & { batch: EditBatch }) {
  const shelves = useMemo(() => shelvesOf(categories), [categories]), { own, items } = useMemo(() => changesOf(batch), [batch]);
  const rows = useRef<ItemListHandle>(null), { done, undone } = turnsOf(batch), titled = isTitled(batch);
  useLayoutEffect(() => {
    feed.reveal = (id) => rows.current?.reveal(id);
    return () => void (feed.reveal = null);
  }, [feed]);
  const met = useSyncExternalStore(feed.met.subscribe, feed.met.get);
  useEffect(() => {
    if (!met.length) return;
    const item = batch.rows.find((one) => one.id === met[0])?.item;
    if (item) rows.current?.reveal(item);
    light(met);
    feed.met.set([]);
  }, [feed, met, batch]);
  const state = feed.snapshot();
  const said = [done > 0 && `改了 ${done} 处`, undone > 0 && `撤销了 ${undone} 处`].filter(Boolean).join('，');
  const header = (
    <div className="ed-head">
      <Lead {...{ feed, batch }}>{`${said || '这里改过的已经删除'}。`}</Lead>
      {own.length > 0 && <ul className="ed-own">{own.map((row) => <OwnRow key={row.id} {...{ feed, row, shelves, titled, onSpot }} />)}</ul>}
    </div>
  );
  if (!state.items.length) return <div className="ed">{header}</div>;
  return (
    <ItemList
      {...list}
      ref={rows}
      state={state}
      source={ALL_SOURCES}
      selectedId={opened}
      header={header}
      onOpen={(item) => onOpen(item)}
      onMenu={onMenu}
      onViewing={() => {}}
      foot={(item) => <Foot {...{ feed, item, shelves }} rows={items.get(item.id) ?? []} />}
    />
  );
}

function OwnRow({ feed, row, shelves, titled, onSpot }: Pick<EditPageProps, 'feed' | 'onSpot'> & { row: EditRow; shelves: Shelves; titled: boolean }) {
  const { place, known, prompt, mine } = row, look = place && shelves.look(place), icon = look?.icon ?? (known ? 'ginkgo' : 'prompt');
  const words = <><Icon name={icon} size="md" /><b data-content="">{didText(row, titled)}</b>{(known || prompt) && mine && <small>原来是你写的</small>}</>;
  // 那一页、那条提示词还在的，点了去看
  const goes = known?.topic || prompt?.id;
  return (
    <>
      <li className={goes ? 'ed-item ed-row' : 'ed-row'} data-edit-spot={row.id} data-off={row.state === 'undone' || undefined}>
        {goes ? <button type="button" className="ed-open part-focus" onClick={() => onSpot(row)}>{words}</button> : words}
        <Turn feed={feed} rows={[row]} title={look?.name ?? known?.name ?? prompt?.title ?? ''} />
      </li>
      <NoteLine feed={feed} rows={[row]} />
    </>
  );
}

/** 一条底下那行：每一处改了什么；撤了的写原来的样子 */
function Foot({ feed, item, rows, shelves }: { feed: EditPageProps['feed']; item: Item; rows: readonly EditRow[]; shelves: Shelves }) {
  return (
    <div className="ed-foot">
      <div className="ed-did" data-off={rows.every((one) => one.state === 'undone') || undefined}>
        {rows.map((row) => (
          <span key={row.id} className="ed-did-one" data-edit-spot={row.id} data-off={row.state === 'undone' || undefined}>
            {row.kind === 'filed' ? <Filed {...{ row, shelves }} /> : row.state === 'undone' ? '已撤销' : didText(row)}
          </span>
        ))}
        <Turn {...{ feed, rows }} title={titleOf(item)} />
      </div>
      <NoteLine as="div" {...{ feed, rows }} />
    </div>
  );
}

function Filed({ row, shelves }: { row: EditRow; shelves: Shelves }): ReactNode {
  const name = (one: EditPlace) => shelves.look(one).name, from = row.from.map(name).join('、');
  if (row.state === 'undone') return from || '已撤销';
  if (!row.to.length) return <><s>{from}</s>已拿出来</>;
  return (
    <>
      {from && <><s>{from}</s><Icon name="arrowRight" size="sm" /></>}
      {row.to.map((one) => <NewTag key={keyOf(one)} {...{ one, shelves }} />)}
    </>
  );
}
