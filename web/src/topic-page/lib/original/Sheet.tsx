// 那张纸：这条收藏是谁的、哪天存的，下面是它的原文。查过的话画着线，一句说完的地方长一片叶子；很长的先收起中间。
// 点中、指着哪一处，由整页直接记在元素上（data-on、data-hot，见 OriginalView.tsx）：几千行字不用跟着重画。
import { Fragment, memo, useMemo, type CSSProperties, type MouseEvent, type ReactNode, type SyntheticEvent } from 'react';
import type { Original, OriginalNote } from '../../../bridge';
import { Icon } from '../../../icons';
import { BARE_URL } from '../../../markdown';
import { dateText } from '../../../shared';
import { ClaimMarkIcon, STANDING_WORDS } from '../ClaimMark';
import { GONE, nameOf, reachable } from '../From';
import { sourceById } from '../../../sources';
import { PlayMark } from '../../../tweet';
import { SEAT } from '../Say';
import { blocksOf, lastRows, reasonsAfter, type Chunk } from './blocks';
import { foldOf, sharesOf } from './cells';
import type { Cut } from './cuts';
import { foldRows, type Part } from './folds';
import type { SheetText } from './sheetText';

const URLS = new RegExp(`(${BARE_URL.source})`);

/** 字里的网址点得开 */
function Words({ text, onOpenUrl }: { text: string; onOpenUrl(url: string): void }) {
  return text.split(URLS).map((piece, i) => {
    if (i % 2 === 0) return piece;
    const open = (event: MouseEvent) => {
      event.preventDefault();
      event.stopPropagation();
      onOpenUrl(piece);
    };
    return (
      <a key={i} className="tp-link part-focus" href={piece} onClick={open}>
        {piece}
      </a>
    );
  });
}

/** 底色和左边、右边的字连着：连着的那一头不收圆角 */
const flat = (left: boolean, right: boolean) => [left && 'left', right && 'right'].filter(Boolean).join(' ') || undefined;
const shares = (a: Cut | undefined, b: Cut | undefined) => !!a && !!b && a.notes.some((note) => b.notes.includes(note));

interface CutsProps {
  cuts: readonly Cut[];
  notes: readonly OriginalNote[];
  onOpenUrl(url: string): void;
}

function Cuts({ cuts, notes, onOpenUrl }: CutsProps) {
  return cuts.map((cut, i) => {
    const words = (text: string) => text && <Words text={text} onOpenUrl={onOpenUrl} />;
    if (!cut.notes.length) return <Fragment key={i}>{words(cut.text)}</Fragment>;
    // 前一截说完了的，中间隔着叶子
    const before = !cuts[i - 1]?.ends.length && shares(cuts[i - 1], cut);
    const bit = (text: string, left: boolean, right: boolean) =>
      text && (
        <span className="or-bit" data-note={cut.notes.join(' ')} data-mark={notes[cut.notes[0]!]!.mark} data-flat={flat(left, right)}>
          {words(text)}
        </span>
      );
    if (!cut.ends.length) return <Fragment key={i}>{bit(cut.text, before, shares(cut, cuts[i + 1]))}</Fragment>;
    return (
      <Fragment key={i}>
        {bit(cut.text, before, true)}
        <span className="tp-nb" data-seat={SEAT.test(cut.stop || cut.tail) || undefined} data-spaced={/^\s/.test(cuts[i + 1]?.text ?? '') || undefined}>
          {bit(cut.tail, cut.text !== '' || before, false)}
          {cut.stop}
          {cut.ends.map((note) => {
            const { mark, text } = notes[note]!;
            return (
              <button key={note} type="button" className="tp-mkb part-focus" data-note={note} data-mark={mark} aria-label={`${STANDING_WORDS[mark]}：${text}`}>
                <ClaimMarkIcon mark={mark} />
              </button>
            );
          })}
        </span>
      </Fragment>
    );
  });
}

interface TextProps extends Pick<CutsProps, 'onOpenUrl'> {
  original: Original;
  text: SheetText;
  /** 点开了哪几截（那一截的 from） */
  opened: ReadonlySet<number>;
  onUnfold(from: number): void;
  /** 只剩一栏时，理由排进纸里 */
  reason: ((note: number) => ReactNode) | null;
}

const Text = memo(function Text({ original, text, opened, onUnfold, reason, onOpenUrl }: TextProps) {
  const { rows, cuts, lost, noted } = text, { notes, media } = original;
  const parts = useMemo(() => foldRows(rows.slice(0, lost), noted), [rows, lost, noted]);
  const last = useMemo(() => lastRows(cuts), [cuts]);
  const gap = ({ from, size }: Part) => (
    <button type="button" className="or-gap part-focus" onClick={() => onUnfold(from)}>
      <span>{`略去 ${size!.toLocaleString('en')} 字`}</span>
      <Icon name="chevronD" size="sm" />
    </button>
  );
  /** 一张表、一段代码里摆着的几行；中间收起来的一截只占一个位置 */
  const linesOf = ({ from, to }: Chunk) => {
    const folded = parts.flatMap((part) => part.inner ?? []).filter((one) => !opened.has(one.from)), lines: (number | Part)[] = [];
    for (let at = from; at < to; ) {
      const part = folded.find((one) => one.from === at);
      lines.push(part ?? at);
      at = part?.to ?? at + 1;
    }
    return lines;
  };
  const said = (row: number, cell = 0) => <Cuts cuts={cuts[row]![cell] ?? []} notes={notes} onOpenUrl={onOpenUrl} />;
  const shots = (row: number) =>
    rows[row]!.shots.flatMap(({ kind, n }) => {
      const thumb = media.find((one) => one.kind === kind && one.n === n)?.thumb;
      return thumb ? [{ key: `${kind}-${n}`, kind, thumb }] : [];
    });
  const lose = (event: SyntheticEvent) => event.currentTarget.parentElement!.toggleAttribute('data-lost', true);
  const strip = (from: number, to: number) => {
    const all = Array.from({ length: to - from }, (_, i) => shots(from + i)).flat();
    return (
      all.length > 0 && (
        <div className="or-shots">
          {all.map(({ key, kind, thumb }) => (
            <span key={key} data-kind={kind}>
              {/* 取不到的不留一块空的 */}
              <img src={thumb} alt="" loading="lazy" draggable={false} onError={lose} />
              {kind === 'video' && <PlayMark />}
            </span>
          ))}
        </div>
      )
    );
  };

  const chunk = ({ from, to }: Chunk) => {
    const row = rows[from]!;
    if (row.kind === 'rule') return <hr className="or-rule" />;
    if (row.kind === 'code') {
      return (
        <pre className="or-code">
          {linesOf({ from, to }).map((at) =>
            typeof at === 'number' ? (
              <div key={at} className="or-line">
                {cuts[at]![0]!.length ? said(at) : <br />}
              </div>
            ) : (
              <Fragment key={at.from}>{gap(at)}</Fragment>
            ),
          )}
        </pre>
      );
    }
    if (row.kind === 'cells') {
      const shares = sharesOf(rows.slice(from, to)), tracks = shares.map((share) => `minmax(min-content, ${share.toFixed(2)}fr)`).join(' ');
      return (
        <div className="or-table part-fade-x">
          <div role="table" style={{ '--tracks': tracks } as CSSProperties}>
            {linesOf({ from, to }).map((at) =>
              typeof at === 'number' ? (
                <div key={at} role="row" className="or-line or-tr" data-top={rows[at]!.top || undefined}>
                  {rows[at]!.cells.map((spans, cell) => (
                    <span key={cell} role={rows[at]!.top ? 'columnheader' : 'cell'} data-long={foldOf(spans)}>
                      {said(at, cell)}
                    </span>
                  ))}
                </div>
              ) : (
                <div key={at.from} role="row" className="or-tr or-skip">
                  <span role="cell" aria-colspan={shares.length}>
                    {gap(at)}
                  </span>
                </div>
              ),
            )}
          </div>
        </div>
      );
    }
    if (!row.cells.flat().length) return strip(from, to);
    const Line = row.kind === 'head' ? 'h3' : 'p', inset = row.level ? ({ '--in': row.level } as CSSProperties) : undefined;
    return (
      <>
        <Line className="or-line" data-kind={row.kind} data-level={row.level || undefined} style={inset}>
          {said(from)}
        </Line>
        {strip(from, to)}
      </>
    );
  };

  const stretch = (part: Chunk, foot?: ReactNode) => {
    const blocks = blocksOf(rows, part), after = reason && reasonsAfter(blocks, last);
    const reasons = (one: Chunk) => after?.get(one.from)?.map((note) => <Fragment key={note}>{reason!(note)}</Fragment>);
    return blocks.map(({ quoted, chunks }) => {
      const end = chunks.at(-1)!;
      return (
        <Fragment key={end.from}>
          <div className="or-block" data-quoted={quoted || undefined}>
            {chunks.map((one) => (
              <Fragment key={one.from}>
                {chunk(one)}
                {one !== end && reasons(one)}
              </Fragment>
            ))}
            {foot}
          </div>
          {reasons(end)}
        </Fragment>
      );
    });
  };

  return (
    <>
      {parts.map((part) =>
        part.size === undefined || opened.has(part.from) ? (
          <Fragment key={part.from}>{stretch(part)}</Fragment>
        ) : (
          <Fragment key={part.from}>{gap(part)}</Fragment>
        ),
      )}
      {!original.text && <p className="or-gone">{gone(original)}</p>}
      {lost < rows.length && stretch({ from: lost, to: rows.length }, original.text && <small className="or-missing">原文中找不到此句</small>)}
    </>
  );
});

/** 原文没了，或者读不出来：说一句，有摘下来的原话的接着列 */
function gone({ item, notes }: Original): string {
  const why = item.state === 'deleted' ? '原文已删' : '无法读取原文';
  return notes.length ? `${why}，以下是存入知识库时的原话。` : `${why}。`;
}

interface SheetProps extends TextProps {
  now: Date;
  /** 去那条收藏 */
  onOpenItem(): void;
}

export function Sheet({ now, onOpenItem, ...text }: SheetProps) {
  const { item } = text.original;
  return (
    <section className="or-sheet">
      <header>
        <Icon name={sourceById(item.source)?.icon ?? 'doc'} size="sm" />
        <b>{nameOf(item)}</b>
        <time>{`${dateText(new Date(item.savedAt), now)}存入`}</time>
        {reachable(item) ? (
          <button type="button" className="part-focus" onClick={onOpenItem}>
            打开原文
          </button>
        ) : (
          // 连原文都没有的，下面那句里说了
          text.original.text && <span>{GONE[item.state]}</span>
        )}
      </header>
      <Text {...text} />
    </section>
  );
}
