// 知识点（拿来查的方向）：一条收藏一组，左边是哪条收藏，中间是它拆出的每一句，右边是进了哪个主题，线连着。
// 停在一句或一个主题上，它那几根线亮起来。线只画摆在页面上的这几组（卡片墙只摆看得见的）。窗口窄了不画线，主题写在下面。
import { useLayoutEffect, useRef, type ReactNode } from 'react';
import type { EntryRow } from '../../bridge';
import type { Listing } from '../../knowledge';
import { CardWall } from '../../long-list';
import { kbPage, navGo } from '../../nav';
import { tokenPx } from '../../parts';
import { ageOf } from './age';
import { drawWeave } from './drawWeave';
import { Source } from './Source';
import './weave.css';

/** 找的那几个字在句子里标出来 */
function lit(text: string, q: string): ReactNode {
  const at = q ? text.toLowerCase().indexOf(q.toLowerCase()) : -1;
  if (at < 0) return text;
  return (
    <>
      {text.slice(0, at)}
      <mark>{text.slice(at, at + q.length)}</mark>
      {text.slice(at + q.length)}
    </>
  );
}

const topicsOf = (row: EntryRow) => [...new Map((row.claims ?? []).flatMap((one) => (one.topic ? [[one.topic.id, one.topic] as const] : []))).values()];

/** 指着、键盘停在哪一句或哪个主题：它的线、叶子、名字亮起来 */
function light(box: HTMLElement, target: Element | null) {
  for (const on of box.querySelectorAll('[data-on]')) on.removeAttribute('data-on');
  const hit = target?.closest<HTMLElement>('button[data-k], button[data-t]');
  delete box.dataset.hot;
  if (!hit) return;
  box.dataset.hot = '';
  const { k, t } = hit.dataset;
  const ks = k !== undefined ? [k] : [...box.querySelectorAll<HTMLElement>(`button[data-k][data-of="${t}"]`)].map((one) => one.dataset.k!);
  const topic = t ?? hit.dataset.of;
  for (const one of ks) for (const el of box.querySelectorAll(`[data-k="${one}"]`)) el.setAttribute('data-on', '');
  for (const el of box.querySelectorAll(`g[data-t="${topic}"], button[data-t="${topic}"]`)) el.setAttribute('data-on', '');
}

function Group({ row, q, onOpen }: { row: EntryRow; q: string; onOpen(id: string): void }) {
  const box = useRef<HTMLDivElement>(null);
  const claims = row.claims ?? [];
  const topics = topicsOf(row);
  const says = claims.map((one) => (one.topic ? topics.findIndex((topic) => topic.id === one.topic!.id) : undefined));
  // 每回画出来都照现在的位置重画（在卡片墙量高之前）
  useLayoutEffect(() => drawWeave(box.current!, says));
  useLayoutEffect(() => {
    const el = box.current!;
    const watch = new ResizeObserver(() => drawWeave(el, says));
    watch.observe(el.querySelector('[data-weave-says]')!);
    return () => watch.disconnect();
  }, [row.id, claims.length]);
  return (
    <div
      className="kb-wv-in"
      data-age={ageOf(row.item.savedAt)}
      ref={box}
      onPointerOver={(event) => light(box.current!, event.target as Element)}
      onPointerLeave={() => light(box.current!, null)}
      onFocus={(event) => light(box.current!, event.target)}
      onBlur={() => light(box.current!, null)}
    >
      <svg className="kb-lines" aria-hidden="true" />
      <button type="button" className="kb-wv-src part-focus" onClick={() => onOpen(row.id)}>
        <Source item={row.item} />
        <b>{lit(row.title, q)}</b>
      </button>
      <ol className="kb-wv-says" data-weave-says="">
        {claims.map((one, k) => (
          <li key={one.id}>
            <button type="button" className="part-focus" data-say="" data-k={k} data-of={says[k]} onClick={() => onOpen(row.id)}>
              {lit(one.text, q)}
              <i />
            </button>
          </li>
        ))}
      </ol>
      <div className="kb-wv-tops" data-weave-tops="">
        {topics.map((topic, t) => (
          <button type="button" key={topic.id} className="part-focus" data-t={t} onClick={() => navGo(kbPage(['topic', topic.id]))}>
            {topic.name}
          </button>
        ))}
      </div>
    </div>
  );
}

/** 一张没画出来以前多高：每句照字数折行 */
function estimate(row: EntryRow, width: number): number {
  const perLine = Math.max(8, Math.floor((width - 2 * tokenPx('--kb-wv-side')) / tokenPx('--kb-wv-letter')));
  const lines = (row.claims ?? []).reduce((sum, one) => sum + Math.ceil(one.text.length / perLine), 0);
  return Math.max(tokenPx('--kb-wv-least'), lines * tokenPx('--kb-wv-line'));
}

interface Props {
  listing: Listing;
  rows: readonly EntryRow[];
  q: string;
  onOpen(id: string): void;
  onView(index: number): void;
}

export function Weave({ listing, rows, q, onOpen, onView }: Props) {
  return (
    <CardWall
      className="kb-weave"
      rows={rows}
      rowKey={(row) => row.id}
      estimate={estimate}
      place={`kb/${listing.direction.id}`}
      fromStart
      label={listing.direction.name}
      onView={onView}
      renderCard={(row, _, at) => (
        <li key={at.key} className="kb-wv" style={at.style} data-card-key={at.key}>
          <Group row={row} q={q} onOpen={onOpen} />
        </li>
      )}
    />
  );
}
