// 提示词（主要用来＝复制的方向）：铺成一面墙看着挑。有图的放图，没图的放原文（要换的那几处标绿），下面是题目、亮点、用在哪；
// 视频提示词底下一根线：片子多长线多长、换一次镜头打一个结。停上去露「复制」，拿的是整段原文（列表里只给了前面三百字，复制时再要全的）。
// 按一栏分组的方向（照用途），组名竖着写在左边，往下滚时一直看得见。
import { useState, type ReactNode } from 'react';
import type { EntryRow, WindowShell } from '../../bridge';
import { Icon } from '../../icons';
import type { Listing } from '../../knowledge';
import { CardWall } from '../../long-list';
import { Picture, showToast, tokenPx } from '../../parts';
import { blanks, facts, filmOf, type Film } from './text';
import './promptWall.css';

interface Props {
  shell: WindowShell;
  listing: Listing;
  onOpen(id: string): void;
  onView(index: number): void;
}

/** 视频提示词那根线：片子四十五秒占满一整根，长的就到头 */
function Cuts({ film, onPicture }: { film: Film; onPicture: boolean }) {
  const long = Math.min(1, Math.max(0.2, film.seconds / 45));
  return (
    <span className="kb-cuts" data-picture={onPicture || undefined} aria-hidden="true">
      <span style={{ width: `${long * 100}%` }}>
        {film.cuts.map((at) => (
          <u key={at} style={{ left: `${(at / film.seconds) * 100}%` }} />
        ))}
      </span>
    </span>
  );
}

function Words({ text }: { text: string }) {
  return (
    <span className="kb-words">
      {blanks(text.slice(0, 420)).map((piece, i) => (piece.blank ? <mark key={i}>{piece.text}</mark> : piece.text))}
    </span>
  );
}

/** 复制整段：列表里的不全就先把全的要来 */
async function copy(shell: WindowShell, row: EntryRow): Promise<boolean> {
  let text = row.take?.text ?? '';
  if (!text || row.take?.more) {
    const whole = await shell.knowledge.entry(row.id);
    if (!whole.ok) {
      showToast(`无法复制：${whole.message}`, { icon: 'alert' });
      return false;
    }
    text = whole.value.take?.text ?? text;
  }
  if (!text) {
    showToast('这一条没有可复制的内容', { icon: 'alert' });
    return false;
  }
  shell.copyText(text);
  showToast('已复制', { icon: 'copy' });
  return true;
}

function Card({ shell, row, onOpen }: { shell: WindowShell; row: EntryRow; onOpen(id: string): void }) {
  const [done, setDone] = useState(false);
  const film = filmOf(row);
  const [width, height] = row.coverSize ?? [];
  // 太长的图只露上面一截（高到宽的三分之四）
  const ratio = width && height ? width / Math.min(height, width / 0.75) : 4 / 3;
  const line = facts(row);
  return (
    <>
      <button type="button" className="kb-open part-focus" onClick={() => onOpen(row.id)}>
        <span className="kb-see" data-text={!row.cover || undefined}>
          {row.cover ? <Picture src={row.cover} edge={false} style={{ aspectRatio: ratio }} /> : <Words text={row.take?.text ?? row.summary} />}
          {film && <Cuts film={film} onPicture={!!row.cover} />}
        </span>
        <b>{row.title}</b>
        {row.summary && <i>{row.summary}</i>}
        {line && <small>{line}</small>}
      </button>
      <button
        type="button"
        className="kb-copy part-focus"
        data-done={done || undefined}
        onClick={async () => {
          if (await copy(shell, row)) setDone(true);
        }}
        onBlur={() => setDone(false)}
        onPointerLeave={() => setDone(false)}
      >
        <Icon name={done ? 'check' : 'copy'} size="sm" />
        <span>{done ? '已复制' : '复制'}</span>
      </button>
    </>
  );
}

/** 一张没画出来以前多高：图照比例，原文照字数折行，下面的题目和那两行 */
function estimate(row: EntryRow, colW: number): number {
  const [width, height] = row.coverSize ?? [];
  const perLine = Math.max(8, Math.floor((colW - tokenPx('--sp-32')) / tokenPx('--kb-s14')));
  const words = Math.min(8, Math.ceil(Math.min(420, row.take?.text?.length ?? 40) / perLine) + 1);
  const see = row.cover ? (width && height ? (colW * Math.min(height, width / 0.75)) / width : colW * 0.75) : words * 21 + tokenPx('--sp-32');
  const title = row.title.length * 18 > colW ? 54 : 27;
  return see + tokenPx('--sp-12') + title + (row.summary ? 48 : 0) + (facts(row) ? 22 : 0);
}

export function PromptWall({ shell, listing, onOpen, onView }: Props) {
  const rows = listing.sections.flatMap((section) => section.rows);
  let from = 0;
  const sections: { key: string; from: number; head: ReactNode }[] = [];
  for (const section of listing.sections) {
    if (section.name !== null && section.rows.length) {
      sections.push({
        key: section.name,
        from,
        head: (
          <h2 className="kb-shelf">
            <span>{section.name}</span>
            <small>{section.total}</small>
          </h2>
        ),
      });
    }
    from += section.rows.length;
  }
  return (
    <CardWall
      className="kb-wall"
      data={{ 'data-sections': sections.length ? '' : undefined }}
      rows={rows}
      rowKey={(row) => row.id}
      estimate={estimate}
      place={`kb/${listing.direction.id}`}
      fromStart
      label={listing.direction.name}
      sections={sections.length ? sections : undefined}
      onView={onView}
      renderCard={(row, _, at) => (
        <li key={at.key} className="kb-card" style={at.style} data-card-key={at.key}>
          <Card shell={shell} row={row} onOpen={onOpen} />
        </li>
      )}
    />
  );
}
