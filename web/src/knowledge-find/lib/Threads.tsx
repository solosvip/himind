// 找到的每个主题，从树上那片叶子引一根绿线到右边它的名字前面，落一个点。同一根枝上的几根收成一股（threadPaths.ts）。
// 一股一股长出去；结果换上一批时，原来就在的那几根留着，只长新的。停在右边一组上（鼠标或键盘），别的几根退淡。
// 窄了树让开了整张不画；树上没有的、叶子滚出去了的只画点，那一行滚出去了的都不画。
import { useRef } from 'react';
import { inks, playedSince, ramp, useOverlay, type Overlay } from '../../knowledge-tree';
import { drawDot, drawStrand } from '../../strands';
import type { Bar } from './passSides';
import { threadPaths, type Point } from './threadPaths';

const WIDE = 1.15;
const DOT = 2.4;
/** 别的组停着时，这几根退到几成 */
const FADED = 0.18;
/** 第一股什么时候长、什么时候到（放到几成），点跟着落下；后面的一股比一股晚这么多 */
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
    const found = knots.map((knot) => {
      const { left: x, top: y } = place(knot);
      const id = knot.dataset.knot!;
      const tip = page.querySelector<HTMLElement>(`[data-tip="${CSS.escape(id)}"]`);
      const leaf = tip && place(tip);
      const from: Point | null = leaf && inside(leaf) ? [leaf.left, leaf.top] : null;
      return { id, to: [x, y] as Point, stem: tip?.dataset.stem, from };
    });
    // 同一根枝上的一股；那一行滚出去了的也算在里头：别的线怎么走照着它，不因为它不画了就跳一下
    const drawn = found.filter((one) => one.from);
    const strands = [...new Set(drawn.map((one) => one.stem))].map((stem) => drawn.filter((one) => one.stem === stem));
    const lines = new Map(
      threadPaths(
        strands.map((strand) => strand.map(({ from, to }) => ({ from: from!, to }))),
        bars,
        [tree.top, tree.bottom],
      ).flatMap((paths, k) => paths.map((path, i) => [strands[k]![i]!.id, { path, k }] as const)),
    );
    const on = page.querySelector<HTMLElement>('.kb-fd-topic[data-on] [data-knot]')?.dataset.knot;
    // 停着的那一组自己有线，别的才退淡；退淡的先画，它盖在上面
    const bright = on !== undefined && lines.has(on) ? on : undefined;
    const ink = inks().silk[2];
    for (const { id, to } of [...found].sort((a, b) => Number(a.id === bright) - Number(b.id === bright))) {
      const [x, y] = to;
      if (y < side.top || y > side.bottom) continue;
      const line = lines.get(id);
      const alpha = bright === undefined || id === bright ? 1 : FADED;
      const t = playedSince(born.get(id)!) - (line?.k ?? 0) * GROW.later;
      if (line) drawStrand(pen, line.path, ink, WIDE, alpha, ramp(t, GROW.from, GROW.to));
      drawDot(pen, { x, y, radius: DOT, fill: ink, alpha: alpha * ramp(t, GROW.to - 0.03, GROW.dot) });
    }
  }

  return <canvas ref={useOverlay(play, draw)} className="kb-fd-threads" aria-hidden />;
}
