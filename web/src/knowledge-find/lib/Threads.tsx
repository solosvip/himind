// 找到的每个主题，从树上那片叶子引一根绿线到右边它的名字前面，落一个点。线一根接一根长出去；结果换上一批时，原来就在的那几根留着，只长新的。
// 窄了树让开了整张不画；树上没有的、叶子滚出去了的只画点，那一行滚出去了的都不画。
import { useRef } from 'react';
import { inks, playedSince, ramp, useOverlay, type Overlay } from '../../knowledge-tree';
import { drawDot, drawStrand } from '../../strands';
import type { Bar, Passed } from './passSides';
import { threadPath } from './threadPath';

const WIDE = 1.15;
const DOT = 2.4;
/** 第一根什么时候长、什么时候到（放到几成），点跟着落下；后面的一根比一根晚这么多 */
const GROW = { from: 0.1, to: 0.45, dot: 0.52, later: 0.03 };
/** 名字上头、叶子底下还算它占着的 */
const OVER = 5;
const UNDER = 7;

export function Threads({ play }: { play: string }) {
  /** 每个主题的线从什么时候起长 */
  const born = useRef(new Map<string, number>()).current;

  function draw({ pen, page, box }: Overlay) {
    const place = (el: Element): Bar => {
      const r = el.getBoundingClientRect();
      return { left: r.left - box.left, right: r.right - box.left, top: r.top - box.top, bottom: r.bottom - box.top };
    };
    const knots = [...page.querySelectorAll<HTMLElement>('[data-knot]')];
    const here = new Set(knots.map((knot) => knot.dataset.knot!));
    for (const id of born.keys()) if (!here.has(id)) born.delete(id);
    for (const id of here) if (!born.has(id)) born.set(id, performance.now());
    const tree = place(page.querySelector('.kb-fd-tree')!);
    const side = place(page.querySelector('.kb-fd-side')!);
    if (tree.right <= tree.left) return;
    const inside = ({ left, top }: Bar) => left > tree.left && left < tree.right && top > tree.top && top < tree.bottom;
    // 退下去的主干名也绕开：它淡，还是看得见
    const bars = [...page.querySelectorAll<HTMLElement>('.kt-name:not(:empty), .kt-trunk')].map((name): Bar => {
      const { left, right, top, bottom } = place(name);
      const leaves = parseFloat(name.style.getPropertyValue('--kt-h')) || 0;
      return { left, right, top: top - OVER, bottom: bottom + leaves + UNDER };
    });
    const ink = inks().silk[2];
    const passed: Passed = new Map();
    knots.forEach((knot, k) => {
      const { left: x, top: y } = place(knot);
      const id = knot.dataset.knot!;
      const tip = page.querySelector(`[data-tip="${CSS.escape(id)}"]`);
      const from = tip && place(tip);
      // 那一行滚出去了的也走一遍：别的线让多少照着它，不因为它不画了就跳一下
      const path = from && inside(from) && threadPath([from.left, from.top], [x, y], bars, passed);
      if (y < side.top || y > side.bottom) return;
      const t = playedSince(born.get(id)!) - k * GROW.later;
      if (path) drawStrand(pen, path, ink, WIDE, 1, ramp(t, GROW.from, GROW.to));
      drawDot(pen, { x, y, radius: DOT, fill: ink, alpha: ramp(t, GROW.to - 0.03, GROW.dot) });
    });
  }

  return <canvas ref={useOverlay(play, draw)} className="kb-fd-threads" aria-hidden />;
}
