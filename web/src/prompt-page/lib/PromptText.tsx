// 展开的那块里的全文：留给人换的那几处点一下整段选中，打字就换掉，同名的一起变；Tab 去下一处，回车、Esc 收手。别的字只看不能改。
// 能改的那几处是空的 contentEditable，字从外面写进去：正在里面打字时不写，不然光标会跳。
import { useLayoutEffect, useRef, type KeyboardEvent } from 'react';
import type { Prompt } from '../../bridge';
import { isComposing } from '../../parts';
import { slotName, type Fills } from '../../prompts';
import { piecesOf } from './textPieces';

export interface PromptTextProps {
  prompt: Prompt;
  fills: Fills;
  onFill(raw: string, to: string): void;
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

export function PromptText({ prompt, fills, onFill }: PromptTextProps) {
  const named = new Set<string>();
  return piecesOf(prompt).map(({ kind, at, text }) => {
    if (kind === 'plain') return text;
    if (kind !== 'slot') return <span key={at} className="prompt-dim">{text}</span>;
    const first = !named.has(text);
    named.add(text);
    return <Slot key={at} raw={text} now={fills[text]} first={first} onFill={onFill} />;
  });
}

/** first：同名的几处里头一处，Tab 只停在它上面 */
function Slot({ raw, now, first, onFill }: { raw: string; now: string | undefined; first: boolean; onFill(raw: string, to: string): void }) {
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
      const all = [...event.currentTarget.parentElement!.querySelectorAll<HTMLElement>(SLOTS)], here = all.findIndex((one) => one.dataset.slotRaw === raw);
      const next = all[here + (event.shiftKey ? -1 : 1)];
      if (!next) return;
      pick(next);
    } else return;
    event.preventDefault();
    event.stopPropagation();
  };
  return (
    <span ref={at} className="prompt-slot" role="textbox" aria-label={slotName(raw)} contentEditable="plaintext-only" spellCheck={false}
      data-slot-raw={raw} data-set={now === undefined ? undefined : ''} tabIndex={first ? undefined : -1} onKeyDown={onKeyDown}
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
