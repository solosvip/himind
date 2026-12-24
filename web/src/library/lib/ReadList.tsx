// 写作方法（拿来读的方向）：第一句放大；下面一根线，长短是每 100 个看到的人有几个存；再下面一行是用了什么写法。
// 右边是哪条收藏和它的数。用户自己加的方向没选排法的也照这一种。
import { Fragment } from 'react';
import type { EntryRow } from '../../bridge';
import type { Listing } from '../../knowledge';
import { CardWall } from '../../long-list';
import { tokenPx } from '../../parts';
import { countText } from '../../shared';
import { leafPath } from '../../strands';
import { Words } from '../../topic-page';
import { shelved } from './Shelved';
import { Source } from './Source';
import { savedRate } from './text';
import './readList.css';

/** 每 100 个看到的人 3.2 个存，线就是满的 */
const FULL = 3.2;

export function Rate({ rate }: { rate: number }) {
  const long = Math.min(1, Math.max(0.01, rate / FULL));
  return (
    <span className="kb-op-rate">
      <span className="kb-rate" aria-hidden="true">
        <i style={{ width: `${long * 100}%` }} />
        <svg viewBox="-8 -14 16 16">
          <path d={leafPath(12)} />
        </svg>
      </span>
      <em>
        每 100 个看到的人 <b>{rate.toFixed(1)}</b> 个存
      </em>
    </span>
  );
}

function Entry({ row, onOpen }: { row: EntryRow; onOpen(id: string): void }) {
  const rate = savedRate(row.item.stats);
  // 平台给了哪个数就写哪个
  const counts = [['看', row.item.stats?.views], ['存', row.item.stats?.saves]] as const;
  const known = counts.filter((one): one is readonly ['看' | '存', number] => typeof one[1] === 'number');
  return (
    <div className="kb-op-in">
      <button type="button" className="kb-op-open part-focus" onClick={() => onOpen(row.id)}>
        <q>
          <Words text={row.take?.text ?? row.summary} />
        </q>
        {rate !== null && <Rate rate={rate} />}
        <span className="kb-op-why">{row.title}</span>
      </button>
      <aside>
        <Source item={row.item} />
        {known.length > 0 && (
          <dl>
            {known.map(([label, n]) => (
              <Fragment key={label}>
                <dt>{label}</dt>
                <dd>{countText(n, ' ')}</dd>
              </Fragment>
            ))}
          </dl>
        )}
      </aside>
    </div>
  );
}

/** 一张没画出来以前多高：第一句照字数折几行，下面那根线、写法和空当 */
function estimate(row: EntryRow, width: number): number {
  const perLine = Math.max(8, Math.floor(Math.min(width, tokenPx('--kb-quote-w')) / tokenPx('--kb-op-letter')));
  return tokenPx('--kb-op-rest') + tokenPx('--kb-op-line') * Math.ceil((row.take?.text ?? row.summary).length / perLine);
}

export function ReadList({ listing, onOpen, onView }: { listing: Listing; onOpen(id: string): void; onView(index: number): void }) {
  const { rows, sections } = shelved(listing);
  return (
    <CardWall
      className="kb-read"
      data={{ 'data-sections': sections ? '' : undefined }}
      rows={rows}
      rowKey={(row) => row.id}
      estimate={estimate}
      place={`kb/${listing.direction.id}`}
      fromStart
      label={listing.direction.name}
      sections={sections}
      onView={onView}
      renderCard={(row, _, at) => (
        <li key={at.key} className="kb-op" style={at.style} data-card-key={at.key}>
          <Entry row={row} onOpen={onOpen} />
        </li>
      )}
    />
  );
}
