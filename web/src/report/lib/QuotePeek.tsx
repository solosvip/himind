// 指着小数字出来的小卡：谁说的、哪个平台、哪天，下面是那句原话。
import { useEffect, useLayoutEffect, useRef, useState, type PointerEvent } from 'react';
import { createPortal } from 'react-dom';
import { tokenPx } from '../../parts';
import { SourceFace, whoSaid } from './SourceFace';
import type { Spot } from './readReport';

interface Pointed {
  spot: Spot;
  at: DOMRect;
}

/** 停这么久才出，划过去不闪 */
const REST_MS = 90;

export function usePeek(spots: readonly Spot[]) {
  const [pointed, setPointed] = useState<Pointed | null>(null), over = useRef<Element | null>(null), timer = useRef(0);
  const hide = () => {
    clearTimeout(timer.current);
    over.current = null;
    setPointed(null);
  };
  useEffect(() => {
    if (!pointed) return;
    // 滚开了、按了键就收
    window.addEventListener('scroll', hide, true);
    window.addEventListener('keydown', hide, true);
    return () => {
      window.removeEventListener('scroll', hide, true);
      window.removeEventListener('keydown', hide, true);
    };
  }, [pointed]);
  useEffect(() => () => clearTimeout(timer.current), []);
  const onPointerOver = ({ target }: PointerEvent) => {
    const cite = target instanceof Element ? target.closest<HTMLElement>('[data-cite]') : null;
    if (cite === over.current) return;
    hide();
    over.current = cite;
    const spot = cite && spots[Number(cite.dataset.cite)];
    if (cite && spot) timer.current = window.setTimeout(() => setPointed({ spot, at: cite.getBoundingClientRect() }), REST_MS);
  };
  return { pointed, hide, over: { onPointerOver, onPointerLeave: hide } };
}

export function QuotePeek({ pointed, now }: { pointed: Pointed | null; now: Date }) {
  const card = useRef<HTMLDivElement>(null);
  useLayoutEffect(() => {
    const el = card.current;
    if (!el || !pointed) return;
    const { at } = pointed, edge = tokenPx('--sp-12'), gap = tokenPx('--sp-8'), { offsetWidth: w, offsetHeight: h } = el;
    const up = at.top - h - gap > tokenPx('--tb-band');
    el.style.left = `${Math.round(Math.max(edge, Math.min(window.innerWidth - w - edge, at.left + at.width / 2 - w / 2)))}px`;
    el.style.top = `${Math.round(up ? at.top - h - gap : at.bottom + gap)}px`;
  }, [pointed]);
  if (!pointed) return null;
  const { source, quote } = pointed.spot, { name, where } = whoSaid(source, now);
  return createPortal(
    <div ref={card} className="rp-peek" role="tooltip">
      <div className="rp-peek-who"><SourceFace source={source} size="xs" /><b>{name}</b>{where && <span>{where}</span>}</div>
      <p>{source.gone ? '原内容已删除' : (quote ?? source.title)}</p>
    </div>,
    document.body,
  );
}
