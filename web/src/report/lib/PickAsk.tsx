// 在正文里选中几个字：旁边浮出一颗「修改这一段」，点了（或按 ⌘J）光标到底下的框里，拿着这几个字说要怎么改。
import { useEffect, useLayoutEffect, useRef, useState, type RefObject } from 'react';
import { createPortal } from 'react-dom';
import { Icon } from '../../icons';
import { Keycap, tokenPx } from '../../parts';
import { useKeyText } from '../../shortcuts';

export interface PickAskProps {
  body: RefObject<HTMLElement | null>;
  onAsk(): void;
}

/** 选中的字在正文里：头一行、末一行在哪 */
function pickedIn(body: HTMLElement | null) {
  const at = getSelection();
  if (!body || !at?.rangeCount || at.isCollapsed || !String(at).trim()) return null;
  const range = at.getRangeAt(0), lines = [...range.getClientRects()].filter((one) => one.width > 1);
  return body.contains(range.startContainer) && lines.length ? { first: lines[0]!, last: lines.at(-1)! } : null;
}

export function PickAsk({ body, onAsk }: PickAskProps) {
  const [spot, setSpot] = useState<ReturnType<typeof pickedIn>>(null), pill = useRef<HTMLButtonElement>(null), key = useKeyText()('ask');
  useEffect(() => {
    // 还按着、还在拖的时候不出来挡着
    let down = false;
    const look = () => setSpot(down ? null : pickedIn(body.current));
    const press = ({ target }: PointerEvent) => {
      if (pill.current?.contains(target as Node)) return;
      down = true;
      setSpot(null);
    };
    const lift = () => {
      down = false;
      requestAnimationFrame(look);
    };
    const all: [string, EventListener][] = [
      ['pointerdown', press as EventListener], ['pointerup', lift], ['pointercancel', lift], ['selectionchange', look], ['scroll', look],
    ];
    all.forEach(([name, run]) => document.addEventListener(name, run, true));
    window.addEventListener('resize', look);
    return () => {
      all.forEach(([name, run]) => document.removeEventListener(name, run, true));
      window.removeEventListener('resize', look);
    };
  }, [body]);
  useLayoutEffect(() => {
    const el = pill.current;
    if (!el || !spot) return;
    const gap = tokenPx('--sp-8'), edge = tokenPx('--sp-12'), { offsetWidth: w, offsetHeight: h } = el, up = spot.first.top - gap - h;
    el.style.left = `${Math.round(Math.max(edge, Math.min(innerWidth - w - edge, spot.first.left + spot.first.width / 2 - w / 2)))}px`;
    el.style.top = `${Math.round(up > tokenPx('--tb-band') ? up : spot.last.bottom + gap)}px`;
  }, [spot]);
  if (!spot) return null;
  return createPortal(
    // 点它的时候选中的字留着
    <button ref={pill} type="button" className="rp-pick" onPointerDown={(event) => event.preventDefault()} onMouseDown={(event) => event.preventDefault()}
      onClick={onAsk}>
      <Icon name="reply" size="sm" />修改这一段{key && <Keycap>{key}</Keycap>}
    </button>,
    document.body,
  );
}
