// 点名改的一批（「给这几条标星」「把做菜的都放进新分类」）：改分类自己的几处写在最上面，下面照平常的列表一条一条排，每条底下写着原来在哪、改成了什么，一处处撤得回去。
import { useLayoutEffect, useMemo, useRef, type ReactNode } from 'react';
import type { EditBatch, EditPlace, EditRow, Item } from '../../bridge';
import { Icon } from '../../icons';
import { ItemList, type ItemListHandle } from '../../item-list';
import { ALL_SOURCES } from '../../sources';
import { Lead } from './Lead';
import { PathName } from './PathName';
import type { EditPageProps } from './props';
import { changesOf, didText, turnsOf } from './readEdits';
import { shelvesOf, type Shelves } from './shelves';
import { Turn } from './Turn';

export function ChangePage({ feed, batch, categories, opened, onOpen, onMenu, ...list }: EditPageProps & { batch: EditBatch }) {
  const shelves = useMemo(() => shelvesOf(categories), [categories]), { own, items } = useMemo(() => changesOf(batch), [batch]);
  const rows = useRef<ItemListHandle>(null), { done, undone } = turnsOf(batch);
  useLayoutEffect(() => {
    feed.reveal = (id) => rows.current?.reveal(id);
    return () => void (feed.reveal = null);
  }, [feed]);
  const state = feed.snapshot();
  const said = [done > 0 && `改了 ${done} 处`, undone > 0 && `撤销了 ${undone} 处`].filter(Boolean).join('，');
  const header = (
    <div className="ed-head">
      <Lead {...{ feed, batch }}>{`${said || '这里改过的收藏已经删除'}。`}</Lead>
      {own.length > 0 && <ul className="ed-own">{own.map((row) => <OwnRow key={row.id} {...{ feed, row, shelves }} />)}</ul>}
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

function OwnRow({ feed, row, shelves }: { feed: EditPageProps['feed']; row: EditRow; shelves: Shelves }) {
  return (
    <li className="ed-row" data-off={row.state === 'undone' || undefined}>
      {row.place && <Icon name={shelves.look(row.place).icon} size="md" />}
      <b data-content="">{didText(row)}</b>
      <Turn feed={feed} rows={[row]} />
    </li>
  );
}

/** 一条底下那行：每一处改了什么；撤了的写原来的样子 */
function Foot({ feed, rows, shelves }: { feed: EditPageProps['feed']; item: Item; rows: readonly EditRow[]; shelves: Shelves }) {
  return (
    <div className="ed-did" data-off={rows.every((one) => one.state === 'undone') || undefined}>
      {rows.map((row) => (
        <span key={row.id} className="ed-did-one" data-off={row.state === 'undone' || undefined}>
          {row.kind === 'filed' ? <Filed {...{ row, shelves }} /> : row.state === 'undone' ? '已撤销' : didText(row)}
        </span>
      ))}
      <Turn {...{ feed, rows }} />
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
      {row.to.map((one) => (
        <span key={`${one.up}/${one.name}`} className="tag" data-new="">
          <Icon name="plus" size="sm" /><span className="tag-label" data-content=""><PathName {...shelves.look(one)} /></span>
        </span>
      ))}
    </>
  );
}
