// 一处改动的三种行，下面跟着它的标注（NoteLine）：归好的一行到底；放错的写从哪一类挪到哪一类；拿不准的后面是像的那几类，点一下放进去，再点一下拿出来。点左边在右边打开这条收藏。
import type { Category, EditPlace } from '../../bridge';
import { categoriesFor } from '../../categories';
import { Icon } from '../../icons';
import { ItemFace } from '../../item-list';
import { AddTag, closeFloat, openPanel, PickOne, Tag } from '../../parts';
import { NoteLine } from './NoteLine';
import { PathName } from './PathName';
import type { RowProps } from './props';
import { keyOf } from './readEdits';
import type { Shelves } from './shelves';
import { titleOf, whoOf } from './titleOf';
import { Turn } from './Turn';

/** 一行外面那一层：是哪条、开着没有、撤了没有 */
export const rowData = ({ row, item, selected }: Pick<RowProps, 'row' | 'item' | 'selected'>) =>
  ({ 'data-edit-item': item.id, 'data-edit-spot': row.id, 'data-selected': selected || undefined, 'data-off': row.state === 'undone' || undefined });

export function ShortRow({ shelves, ...props }: RowProps & { shelves: Shelves }) {
  const { feed, row, item, onOpen } = props, title = titleOf(item), also = row.to.slice(1);
  return (
    <>
      <li className="ed-item ed-row" {...rowData(props)}>
        <button type="button" className="ed-open part-focus" onClick={() => onOpen(item)}>
          <ItemFace item={item} size="xs" />
          <b data-content="">{title}</b>
          {row.state === 'undone' ? <em>没分类</em> : also.length ? also.map((one) => <NewTag key={keyOf(one)} {...{ one, shelves }} />)
            : <small data-content="">{whoOf(item)}</small>}
        </button>
        <Turn {...{ feed, title }} rows={[row]} />
      </li>
      <NoteLine feed={feed} rows={[row]} />
    </>
  );
}

/** 刚放进去的一类 */
export const NewTag = ({ one, shelves }: { one: EditPlace; shelves: Shelves }) => (
  <span className="tag" data-new=""><Icon name="plus" size="sm" /><span className="tag-label" data-content=""><PathName {...shelves.look(one)} /></span></span>
);

function Told({ row, item, onOpen }: Pick<RowProps, 'row' | 'item' | 'onOpen'>) {
  return (
    <button type="button" className="ed-open part-focus" onClick={() => onOpen(item)}>
      <ItemFace item={item} size="xs" />
      <span data-content=""><b>{titleOf(item)}</b><small>{row.why ?? whoOf(item)}</small></span>
    </button>
  );
}

export function WrongRow({ shelves, ...props }: RowProps & { shelves: Shelves }) {
  const { feed, row, item } = props, name = (one: EditPlace) => shelves.look(one).name;
  return (
    <>
      <li className="ed-item ed-line" {...rowData(props)}>
        <Told {...props} />
        <p className="ed-way" data-content="">
          {row.state === 'undone' ? <span>{row.from.map(name).join('、')}</span> : (
            <><s>{row.from.map(name).join('、')}</s><Icon name="arrowRight" size="sm" /><span>{row.to.map(name).join('、') || '尚未归类'}</span></>
          )}
        </p>
        <Turn {...{ feed }} title={titleOf(item)} rows={[row]} />
      </li>
      <NoteLine feed={feed} rows={[row]} />
    </>
  );
}

export function AskRow({ shelves, categories, running, ...props }: RowProps & { shelves: Shelves; categories: readonly Category[]; running: boolean }) {
  const { feed, row, item } = props, [now] = row.to;
  const more = (at: HTMLElement) => {
    const all = categoriesFor(item.source, categories).map(({ id, name, parent }) => {
      const note = parent === null ? null : shelves.look({ id, name, up: null }).up;
      return { id: String(id), name, ...(note && { note }) };
    });
    const pick = ({ id }: { id: string }) => {
      closeFloat();
      void feed.pick(row.id, Number(id));
    };
    const words = { search: '查找分类', list: '放进哪个分类', none: '没有找到' };
    openPanel(at, () => <PickOne {...{ all, words }} onPick={pick} />, { align: 'end', label: '放进分类' });
  };
  return (
    <li className="ed-item ed-line ed-ask" {...rowData(props)}>
      <Told {...props} />
      {!running && (
        <div className="ed-picks">
          {row.options.map((one) => {
            const { name, up, icon } = shelves.look(one), on = now !== undefined && keyOf(now) === keyOf(one);
            return one.id !== null && (
              <Tag key={one.id} icon={icon} pressed={on} onClick={() => void feed.pick(row.id, on ? null : one.id)}>
                <span data-content=""><PathName {...{ name, up }} /></span>
              </Tag>
            );
          })}
          <AddTag onClick={(event) => more(event.currentTarget)}>{row.options.length ? '别的' : '放进分类'}</AddTag>
        </div>
      )}
    </li>
  );
}
