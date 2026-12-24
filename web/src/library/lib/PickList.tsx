// 选题（拿来挑的方向）：题目放大了看，下面是从哪个角度讲；右边是给谁看、趁不趁早这些短栏和来源。左边一颗星，工具栏里能只看标星的。
import { Fragment } from 'react';
import type { EntryRow, WindowShell } from '../../bridge';
import { changeKnowledge, type Listing } from '../../knowledge';
import { CardWall } from '../../long-list';
import { RowButton, showToast, tokenPx } from '../../parts';
import { Source } from './Source';
import { Phrased } from './Phrased';
import './pickList.css';

async function star(shell: WindowShell, row: EntryRow): Promise<void> {
  const done = await changeKnowledge(shell, { op: 'star', id: row.id, on: !row.starred });
  if (!done.ok) showToast(`无法${row.starred ? '取消星标' : '标星'}：${done.message}`, { icon: 'alert' });
}

interface Props {
  shell: WindowShell;
  listing: Listing;
  rows: readonly EntryRow[];
  onOpen(id: string): void;
  onView(index: number): void;
}

/** 一张没画出来以前多高：题目和那一句照字数折行 */
function estimate(row: EntryRow, width: number): number {
  const main = Math.min(width, tokenPx('--kb-pick-main'));
  const lines = (text: string, letter: string) => Math.ceil(text.length / Math.max(6, Math.floor(main / tokenPx(letter))));
  const title = lines(row.title, '--kb-pick-letter') * tokenPx('--kb-pick-line');
  return tokenPx('--kb-pick-rest') + title + lines(row.summary, '--kb-pick-say-letter') * tokenPx('--kb-pick-say-line');
}

export function PickList({ shell, listing, rows, onOpen, onView }: Props) {
  const first = rows[0]?.id;
  return (
    <CardWall
      className="kb-wall kb-pick"
      rows={rows}
      rowKey={(row) => row.id}
      estimate={estimate}
      place={`kb/${listing.direction.id}`}
      fromStart
      label={listing.direction.name}
      onView={onView}
      renderCard={(row, _, at) => (
        <li key={at.key} className="kb-pi" style={at.style} data-card-key={at.key} data-first={row.id === first || undefined}>
          <div className="kb-pi-in">
            <RowButton
              icon={row.starred ? 'starFill' : 'star'}
              iconSize="md"
              tone="star"
              label={row.starred ? '取消星标' : '标星'}
              pressed={row.starred}
              onClick={() => void star(shell, row)}
            />
            <button type="button" className="kb-pi-open part-focus" onClick={() => onOpen(row.id)}>
              <b>
                <Phrased text={row.title} />
              </b>
              <span>{row.summary}</span>
            </button>
            <dl>
              {row.fields.map((one) => (
                <Fragment key={one.name}>
                  <dt>{one.name}</dt>
                  <dd>{one.text}</dd>
                </Fragment>
              ))}
              <dt>来自</dt>
              <dd>
                <Source item={row.item} />
              </dd>
            </dl>
          </div>
        </li>
      )}
    />
  );
}
