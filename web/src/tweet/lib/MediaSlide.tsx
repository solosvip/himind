// 几张图左右滑着看（界面整理第 02 张，照 X 的多图）：一样高，第一张和字对齐，滑出去的一直到这一条的两边（出去多远由外面给 --bleed-l、--bleed-r）。
// 触控板横着划，或者点左右两颗圆箭头：鼠标放上来才出，开头只有向右的，中间两颗都有，到底只有向左的；用键盘挪到箭头上也出来。
// start：一画出来就滑到这一张（按意思搜命中的那张）。
import { useCallback, useLayoutEffect, useRef, useState, type MouseEvent, type ReactNode } from 'react';
import { Icon } from '../../icons';

type At = 'start' | 'middle' | 'end';

/** 离头尾这么近就算到头（触控板停下时差一两个像素） */
const NEAR = 8;

export function MediaSlide({ ratio, start = null, children }: { ratio: number; start?: number | null; children: ReactNode }) {
  const strip = useRef<HTMLDivElement>(null);
  const [at, setAt] = useState<At>('start');

  const look = useCallback(() => {
    const el = strip.current;
    if (el) setAt(el.scrollLeft < NEAR ? 'start' : el.scrollLeft > el.scrollWidth - el.clientWidth - NEAR ? 'end' : 'middle');
  }, []);

  useLayoutEffect(() => {
    const el = strip.current;
    if (!el) return;
    if (start) el.scrollLeft = placeOf(el)[start] ?? 0;
    look();
  }, [start, look]);

  const go = (way: 1 | -1) => (event: MouseEvent) => {
    event.stopPropagation();
    const el = strip.current;
    if (!el) return;
    const places = placeOf(el);
    const next = way > 0 ? places.find((x) => x > el.scrollLeft + NEAR) : places.findLast((x) => x < el.scrollLeft - NEAR);
    el.scrollTo({ left: next ?? (way > 0 ? el.scrollWidth : 0), behavior: 'smooth' });
  };

  return (
    <div className="tw-media tw-slide" data-at={at} style={{ aspectRatio: String(ratio) }}>
      <div ref={strip} className="tw-slide-strip" onScroll={look}>
        {children}
      </div>
      <Go way="back" label="上一张" off={at === 'start'} onClick={go(-1)} />
      <Go way="on" label="下一张" off={at === 'end'} onClick={go(1)} />
    </div>
  );
}

/** 滑到第几张停在哪：那张的左边和字对齐 */
function placeOf(strip: HTMLElement): number[] {
  const line = parseFloat(getComputedStyle(strip).paddingLeft);
  return [...strip.children].map((one) => (one as HTMLElement).offsetLeft - line);
}

function Go({ way, label, off, onClick }: { way: 'back' | 'on'; label: string; off: boolean; onClick(event: MouseEvent): void }) {
  return (
    <button type="button" className="tw-slide-go part-focus" data-way={way} aria-label={label} disabled={off} onClick={onClick}>
      <Icon name={way === 'back' ? 'arrowLeft' : 'arrowRight'} size="lg" />
    </button>
  );
}
