// 全文（展开的那块、文字那一类的右边）：留给人换的那几处点一下整段选中，打字就换掉，同名的一起变；Tab 去下一处，回车、Esc 收手。别的字只看不能改。
// 能改的那几处是空的 contentEditable，字从外面写进去：正在里面打字时不写，不然光标会跳。
// 有视频在放、又写着时间段的（beats）：一段一块，正放到的那段是黑的（unfold.css），时间点了就到那一秒。
// 在废纸篓里的只能看：那几处就是普通的字，换过的写着换上的。
import { useLayoutEffect, useRef, type KeyboardEvent } from 'react';
import type { Prompt } from '../../bridge';
import { isComposing } from '../../parts';
import { slotName, type Fills } from '../../prompts';
import { blocksOf, clockIn, piecesOf } from './textPieces';

/** 字跟着视频走 */
export interface Beats {
  /** 正放到第几段；这几秒字里没写的是 null */
  on: number | null;
  /** 点了第几段的时间 */
  onGo(beat: number): void;
}

export interface PromptTextProps {
  prompt: Prompt;
  fills: Fills;
  /** 搜的词：标黄 */
  terms: readonly string[];
  onFill(raw: string, to: string): void;
  beats?: Beats | null;
}

const SLOTS = '[data-slot-raw]:not([tabindex="-1"])';

/** 光标放进一处，整段选中；够不着的滚到露出来 */
function pick(slot: HTMLElement) {
  slot.focus({ preventScroll: true });
  selectAll(slot);
  slot.scrollIntoView({ block: 'nearest', behavior: 'auto' });
}

function selectAll(slot: HTMLElement) {
  getSelection()?.selectAllChildren(slot);
}

/** 「填写」：到头一处还没换过的，都换过了就到头一处 */
export function startFilling(text: HTMLElement | null) {
  const all = [...(text?.querySelectorAll<HTMLElement>(SLOTS) ?? [])], next = all.find((one) => !('set' in one.dataset)) ?? all[0];
  if (next) pick(next);
}

export function PromptText({ prompt, fills, terms, onFill, beats }: PromptTextProps) {
  const named = new Set<string>();
  const draw = (from: number, to: number, beat: number | null) => {
    const clock = beat === null ? null : clockIn(prompt.text, prompt.segments[beat]!);
    return piecesOf(prompt, { from, to, terms, clock }).map(({ kind, at, text, hit }) => {
      if (kind === 'plain') return text;
      if (kind === 'mark') return <mark key={at}>{text}</mark>;
      if (kind === 'clock') return <Clock key={at} text={text} onGo={() => beats!.onGo(beat!)} />;
      if (kind === 'tight') return <span key={at} className="prompt-tight">{text}</span>;
      if (kind !== 'slot') return <span key={at} className="prompt-dim">{text}</span>;
      if (prompt.trashed) return hit ? <mark key={at}>{fills[text] ?? text}</mark> : (fills[text] ?? text);
      const first = !named.has(text);
      named.add(text);
      return <Slot key={at} raw={text} now={fills[text]} first={first} hit={hit} onFill={onFill} />;
    });
  };
  if (!beats || !prompt.segments.length) return draw(0, prompt.text.length, null);
  return blocksOf(prompt).map(({ from, to, beat }) => (
    <span key={from} className="prompt-beat" data-beat={beat ?? undefined} data-on={(beat !== null && beat === beats.on) || undefined}>
      {draw(from, to, beat)}
    </span>
  ));
}

/** 一段开头的时间：点了放到那一秒。夹在里面的星号照旧放淡 */
function Clock({ text, onGo }: { text: string; onGo(): void }) {
  const some = text.split('**');
  return (
    <button type="button" className="prompt-clock part-focus" onClick={onGo}>
      {some.map((one, index) => (index ? <span key={index}><span className="prompt-dim">**</span>{one}</span> : one))}
    </button>
  );
}

interface SlotProps {
  raw: string;
  now: string | undefined;
  /** 同名的几处里头一处，Tab 只停在它上面 */
  first: boolean;
  /** 里面有搜的词 */
  hit: boolean | undefined;
  onFill(raw: string, to: string): void;
}

function Slot({ raw, now, first, hit, onFill }: SlotProps) {
  const at = useRef<HTMLSpanElement>(null), fresh = useRef(false);
  useLayoutEffect(() => {
    const el = at.current!;
    if (document.activeElement !== el && el.textContent !== (now ?? raw)) el.textContent = now ?? raw;
  });
  const onKeyDown = (event: KeyboardEvent<HTMLElement>) => {
    if (isComposing(event.nativeEvent)) return;
    if (event.key === 'Enter' || event.key === 'Escape') {
      event.currentTarget.blur();
      getSelection()?.removeAllRanges();
    } else if (event.key === 'Tab') {
      const all = [...event.currentTarget.closest('.prompt-run')!.querySelectorAll<HTMLElement>(SLOTS)];
      const here = all.findIndex((one) => one.dataset.slotRaw === raw), next = all[here + (event.shiftKey ? -1 : 1)];
      if (!next) return;
      pick(next);
    } else return;
    event.preventDefault();
    event.stopPropagation();
  };
  return (
    <span ref={at} className="prompt-slot" role="textbox" aria-label={slotName(raw)} contentEditable="plaintext-only" spellCheck={false}
      data-slot-raw={raw} data-set={now === undefined ? undefined : ''} data-hit={hit} tabIndex={first ? undefined : -1} onKeyDown={onKeyDown}
      onFocus={(event) => {
        fresh.current = now === undefined;
        if (fresh.current) selectAll(event.currentTarget);
      }}
      // 用鼠标点进来的：浏览器会在选中以后再放一次光标，松手时补选一回
      onClick={(event) => {
        if (fresh.current && getSelection()?.isCollapsed) selectAll(event.currentTarget);
        fresh.current = false;
      }}
      onInput={(event) => onFill(raw, (event.currentTarget.textContent ?? '').replace(/\s*\n\s*/g, ' '))}
      onBlur={(event) => {
        if (!event.currentTarget.textContent?.trim()) event.currentTarget.textContent = raw;
      }}
    />
  );
}
