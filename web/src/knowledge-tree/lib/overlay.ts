// 盖在树和右边那一栏上面的一张画布（最近更新落进土里的那根线、找到的主题引过去的那几根）。
// 窗口变了、树重新长了、两栏滚了、点中了别的、小卡出来了都重画；框和小卡那儿让开，线像是从它们后面过去的。
import { useLayoutEffect, useRef, type RefObject } from 'react';
import { fitCanvas } from '../../strands';
import { playedSince, playFrom } from './play';

export interface Overlay {
  pen: CanvasRenderingContext2D;
  /** 画布盖着的那一页，和它在窗口里的位置（画的时候减掉左上角） */
  page: HTMLElement;
  box: DOMRect;
}

/** play 换了从头放一遍；draw 里的 t 是放到几成（0 到 1），减弱动态效果时一上来就是 1 */
export function useOverlay(play: string, draw: (on: Overlay, t: number) => void): RefObject<HTMLCanvasElement | null> {
  const ref = useRef<HTMLCanvasElement>(null);
  const latest = useRef(draw);
  latest.current = draw;
  useLayoutEffect(() => {
    const canvas = ref.current!;
    const page = canvas.parentElement!;
    const at = performance.now();
    const paint = (t: number) => {
      canvas.toggleAttribute('data-playing', t < 1);
      const box = page.getBoundingClientRect();
      const pen = fitCanvas(canvas, box.width, box.height);
      pen.save();
      for (const over of page.querySelectorAll('.kt-ask, .kt-peek')) {
        const r = over.getBoundingClientRect();
        pen.beginPath();
        pen.rect(0, 0, box.width, box.height);
        pen.roundRect(r.left - box.left, r.top - box.top, r.width, r.height, parseFloat(getComputedStyle(over).borderTopLeftRadius) || 0);
        pen.clip('evenodd');
      }
      latest.current({ pen, page, box }, t);
      pen.restore();
    };
    const again = () => paint(playedSince(at));
    const sized = new ResizeObserver(again);
    sized.observe(page);
    const moved = new MutationObserver(again);
    moved.observe(page, { subtree: true, childList: true, attributes: true, attributeFilter: ['style', 'data-on'] });
    const events = ['scroll', 'animationend', 'transitionend'];
    for (const event of events) page.addEventListener(event, again, true);
    const stop = playFrom(at, paint);
    return () => {
      stop();
      sized.disconnect();
      moved.disconnect();
      for (const event of events) page.removeEventListener(event, again, true);
    };
  }, [play]);
  return ref;
}
