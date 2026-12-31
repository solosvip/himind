// 不是收藏列表的那几页（写过的报告、一份报告、改动）记住看到哪：点进一份再退回来，还停在刚才的地方。收藏的列表自己记（long-list）。
import { useLayoutEffect, type RefObject } from 'react';
import { scrollParent } from './scrollParent';

const kept = new Map<string, number>();

/** place：这一页叫什么，各记各的；内容还没画出来时交 null */
export function useKeptScroll(box: RefObject<HTMLElement | null>, place: string | null): void {
  useLayoutEffect(() => {
    const scroller = place !== null && box.current && scrollParent(box.current);
    if (!scroller) return;
    scroller.scrollTop = kept.get(place) ?? 0;
    const note = () => void kept.set(place, scroller.scrollTop);
    scroller.addEventListener('scroll', note, { passive: true });
    return () => {
      // 滚完马上点走的，滚动的那一声还没到
      note();
      scroller.removeEventListener('scroll', note);
    };
  }, [box, place]);
}
