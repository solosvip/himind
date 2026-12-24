// 弹出窗口中间那一块能滚时，让人看得出上面、下面还有东西：在窗口上记 data-above（滚过了开头）、data-below（还没到底），
// sheet.css 照它在页头下沿、按钮那一排上沿各画一根细线。
import { useLayoutEffect, type RefObject } from 'react';

/** 差不到半个像素的算到头了 */
const HAIR = 0.5;

export function useScrollEdges(panel: RefObject<HTMLElement | null>, body: RefObject<HTMLElement | null>, on: boolean) {
  useLayoutEffect(() => {
    const box = panel.current;
    const scroller = body.current;
    if (!on || !box || !scroller) return;
    const mark = () => {
      box.toggleAttribute('data-above', scroller.scrollTop > HAIR);
      box.toggleAttribute('data-below', scroller.scrollHeight - scroller.clientHeight - scroller.scrollTop > HAIR);
    };
    mark();
    // 滚、窗口变高矮、里面的东西多了少了、图下好了、展开收起的动画放完，都重新看一眼
    const later = ['scroll', 'load', 'transitionend', 'animationend'] as const;
    for (const type of later) scroller.addEventListener(type, mark, { capture: true, passive: true });
    const sized = new ResizeObserver(mark);
    sized.observe(scroller);
    const changed = new MutationObserver(mark);
    changed.observe(scroller, { childList: true, subtree: true, characterData: true, attributes: true });
    return () => {
      for (const type of later) scroller.removeEventListener(type, mark, { capture: true });
      sized.disconnect();
      changed.disconnect();
    };
  }, [panel, body, on]);
}
