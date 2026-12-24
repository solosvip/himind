// 从选中的那一条引一根线下去。画在两栏上面；提问的框、停上去出的小卡那儿让开，线像是从它们后面过去的。
// 窄了树让开了、那一条滚出去了、树上没有记号（自己改的那种）时不画。
import { useLayoutEffect, useRef } from 'react';
import { inks } from '../../knowledge-tree';
import { drawDot, drawStrand, fitCanvas } from '../../strands';
import { dropPath } from './dropPath';

/** 线从那一条的左边多远处出来、多粗、头上那个点多大 */
const OUT = 14;
const WIDE = 1.35;
const DOT = 2.6;

function draw(canvas: HTMLCanvasElement) {
  const page = canvas.parentElement!;
  const box = page.getBoundingClientRect();
  const pen = fitCanvas(canvas, box.width, box.height);
  const find = (selector: string) => page.querySelector(selector);
  const [seat, from, tree, side] = [find('[data-seat]'), find('li[data-on] .kb-feed-from'), find('.kb-rc-tree'), find('.kb-rc-side')];
  if (!seat?.getClientRects().length || !from || !tree || !side) return;
  const [mark, row, left, right] = [seat, from, tree, side].map((el) => el.getBoundingClientRect()) as [DOMRect, DOMRect, DOMRect, DOMRect];
  const y = row.top + row.height / 2;
  if (y < right.top || y > right.bottom || mark.top > left.bottom || mark.left < left.left || mark.left > left.right) return;
  const start = [row.left - OUT - box.left, y - box.top] as const;
  pen.save();
  for (const over of page.querySelectorAll('.kt-ask, .kt-peek')) {
    const r = over.getBoundingClientRect();
    pen.beginPath();
    pen.rect(0, 0, box.width, box.height);
    pen.roundRect(r.left - box.left, r.top - box.top, r.width, r.height, parseFloat(getComputedStyle(over).borderTopLeftRadius) || 0);
    pen.clip('evenodd');
  }
  const ink = inks().silk[2];
  drawStrand(pen, dropPath(start, right.left - box.left, [mark.left - box.left, mark.top - box.top]), ink, WIDE, 1);
  drawDot(pen, { x: start[0], y: start[1], radius: DOT, fill: ink, alpha: 1 });
  pen.restore();
}

export function Drop() {
  const ref = useRef<HTMLCanvasElement>(null);
  useLayoutEffect(() => {
    const canvas = ref.current!;
    const page = canvas.parentElement!;
    const again = () => draw(canvas);
    // 窗口变了、树重新长了、点中了别的一条、两栏滚了、小卡出来了：都重画
    const sized = new ResizeObserver(again);
    sized.observe(page);
    const moved = new MutationObserver(again);
    moved.observe(page, { subtree: true, childList: true, attributes: true, attributeFilter: ['style', 'data-on'] });
    const events = ['scroll', 'animationend', 'transitionend'];
    for (const event of events) page.addEventListener(event, again, true);
    again();
    return () => {
      sized.disconnect();
      moved.disconnect();
      for (const event of events) page.removeEventListener(event, again, true);
    };
  }, []);
  return <canvas ref={ref} className="kb-drop" aria-hidden />;
}
