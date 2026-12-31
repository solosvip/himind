// 每日检查列的一处：是哪条收藏、哪条提示词、知识库的哪一页，为什么说它不对，从什么改成什么，后面「不改」「改」。
// 点左边去看它：收藏在右边打开，提示词、知识库的到它自己那一页。知识库的多写一行凭的哪句原话。
import type { ReactNode } from 'react';
import type { EditPlace, EditRow, Item } from '../../bridge';
import { Icon } from '../../icons';
import { ItemFace } from '../../item-list';
import { SaidChange } from '../../topic-page';
import { CheckActs } from './CheckActs';
import type { EditFeed } from './editFeed';
import { NoteLine } from './NoteLine';
import type { Shelves } from './shelves';
import { titleOf, whoOf } from './titleOf';

export interface CheckRowProps {
  feed: EditFeed;
  row: EditRow;
  /** 说的是哪条收藏；提示词、知识库的是 null */
  item: Item | null;
  shelves: Shelves;
  selected: boolean;
  onLook(): void;
}

export function CheckRow({ feed, row, item, shelves, selected, onLook }: CheckRowProps) {
  const { known, prompt, quote } = row, title = item ? titleOf(item) : (prompt?.title ?? known?.name ?? '');
  const why = row.why ?? (item ? whoOf(item) : ''), off = row.state === 'declined' || row.state === 'undone';
  return (
    <>
      <li className="ed-item ck-row" data-edit-item={item?.id} data-edit-spot={row.id} data-selected={selected || undefined} data-off={off || undefined}>
        <button type="button" className="ed-open part-focus" onClick={onLook}>
          {item ? <ItemFace item={item} size="xs" /> : <span className="ck-face"><Icon name={known ? 'ginkgo' : 'prompt'} size="md" /></span>}
          <span data-content="">
            <b>{title}</b>
            {why && <small>{why}</small>}
            <span className="ck-way"><Way {...{ row, shelves }} /></span>
            {quote && <small className="ck-quote">{quote.item?.author && `${quote.item.author}：`}{quote.text}</small>}
          </span>
        </button>
        <CheckActs {...{ feed, row, title }} />
      </li>
      <NoteLine feed={feed} rows={[row]} />
    </>
  );
}

function Way({ row, shelves }: Pick<CheckRowProps, 'row' | 'shelves'>): ReactNode {
  const { kind, was, text, known } = row;
  const path = (one: EditPlace) => { const { name, up } = shelves.look(one); return up ? `${up} / ${name}` : name; };
  const turned = (from: string, to: string) => <>{from && <><s>{from}</s><Icon name="arrowRight" size="sm" /></>}<span>{to}</span></>;
  if (kind === 'filed') {
    const to = row.to.map(path).join('、') || '尚未归类';
    return row.from.length ? turned(row.from.map(path).join('、'), to) : <><i>尚未归类</i><Icon name="arrowRight" size="sm" /><span>{to}</span></>;
  }
  if (kind === 'trashed') return '移到废纸篓';
  if (kind === 'removed') return <><s>{known?.said}</s><span>从这一页拿掉</span></>;
  return kind === 'worded' ? <span className="ck-said"><SaidChange was={was ?? ''} now={text ?? ''} /></span> : turned(was ?? '', text ?? '');
}
