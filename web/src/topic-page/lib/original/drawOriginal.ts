// 看原文那一页排好以后量一遍再画：旁边的理由各排多高、从哪几个字牵过去；左边的线，这一条自己的接到纸头，查过的网页接到它撑着的那一句。
import type { OriginalNote } from '../../../bridge';
import { animate, reducedMotion, tokenMs, tokenText } from '../../../parts';
import { EMPTY_SCENE, paint, tween, type Scene, type Tween } from '../../../strands';
import { artLeftOf, HEAD, middle, SHORT, sourceRows, vineBox, vineInks, vinePen, type VineBox } from '../drawPage';
import type { Sites } from '../sites';
import { lineStart, wire } from '../thread';
import { vineScene, type VineFacet } from '../vine';
import { ALARMS } from './heading';
import { stack } from './stack';

export interface Wire {
  /** 第几处批注 */
  note: number;
  d: string;
  x: number;
  y: number;
}

/** 两条理由之间空多少 */
const GAP = 20;
/** 两处批注的线头差不到这么多，算同一行：左边只长一片叶子 */
const LINE = 14;

/** 一处批注在纸上的几块字；叶子也算 */
const bitsOf = (page: HTMLElement, note: number) =>
  [...page.querySelectorAll<HTMLElement>(`.or-line [data-note~="${note}"]`)].filter((one) => one.getClientRects().length > 0);

/** 把理由一条条排到自己那句的旁边，交回牵过去的线。理由比原文长时，页跟着它长 */
export function placeReasons(page: HTMLElement): Wire[] {
  const art = page.querySelector<HTMLElement>('.tp-art')!, side = page.querySelector<HTMLElement>('.or-notes');
  art.style.minHeight = '';
  if (!side) return [];
  const origin = page.getBoundingClientRect(), right = art.getBoundingClientRect().right - origin.left;
  const rows = [...side.querySelectorAll<HTMLElement>(':scope > .or-note')]
    .flatMap((element) => {
      const note = Number(element.dataset.note), own = bitsOf(page, note), line = own[0]?.closest('.or-line');
      if (!line) return [];
      // 表里的一行可以横着滑，线总从纸的右边起
      const start = lineStart(art, { own, row: line, ...(line.matches('.or-tr') ? { whole: 0 } : {}) });
      return [{ element, note, x: start.x - origin.left, y: start.y - origin.top, left: own[0]!.getClientRects()[0]!.left, tall: element.offsetHeight + GAP }];
    })
    .sort((a, b) => a.y - b.y || a.left - b.left);
  const tops = stack(rows.map(({ y, tall }) => ({ want: y - HEAD, tall })), middle(art.querySelector('h1')!) - origin.top - HEAD);
  const x = side.getBoundingClientRect().left - origin.left - SHORT;
  const wires = rows.map((row, i): Wire => {
    row.element.style.top = `${tops[i]}px`;
    const y = tops[i]! + HEAD;
    return { note: row.note, d: wire(row, right, { x, y }), x: x + 1, y };
  });
  const low = Math.max(0, ...rows.map((row, i) => tops[i]! + row.tall));
  art.style.minHeight = `${Math.max(0, low - art.offsetTop)}px`;
  return wires;
}

/** 表放不下时能横着滑：里面头一处批注看不见的，先滑到它 */
export function showInTables(page: HTMLElement): void {
  for (const table of page.querySelectorAll<HTMLElement>('.or-table')) {
    const bit = table.querySelector('.or-bit')?.getBoundingClientRect(), view = table.getBoundingClientRect();
    if (bit && (bit.left < view.left || bit.right > view.right)) table.scrollLeft += bit.left - view.left - (view.width - Math.min(bit.width, view.width)) / 2;
  }
}

/** 左边的线：正看着的是哪条收藏，每处批注翻过哪几处 */
interface Vined {
  item: string;
  notes: readonly OriginalNote[];
  sites: Sites;
  /** 点着第几处 */
  picked: number | null;
}

export interface Drawn {
  box: VineBox;
  scene: Scene;
}

const WHOSE = 'whose';

/** 量好左边那束线：平时亮着这一条自己的那根，点着一处就亮它翻过的几处；没翻过别处的不变 */
export function vineOf(page: HTMLElement, { item, notes, sites, picked }: Vined): Drawn {
  const origin = page.getBoundingClientRect(), artLeft = artLeftOf(page), rows = sourceRows(page);
  const facets: (VineFacet & { notes: number[] })[] = [{ id: WHOSE, y: middle(page.querySelector('.or-sheet > header')!) - origin.top, claims: 4, notes: [] }];
  notes.forEach((note, i) => {
    const first = note.checked.length ? bitsOf(page, i)[0]?.getClientRects()[0] : undefined;
    if (!first) return;
    const y = first.top + first.height / 2 - origin.top, red = ALARMS.has(note.mark), near = facets.find((one) => Math.abs(one.y - y) < LINE);
    if (near) Object.assign(near, { notes: [...near.notes, i], red: near.red || red });
    else facets.push({ id: `n${i}`, y, claims: 0, notes: [i], red });
  });
  const checked = (note: number) => sites.of({ id: notes[note]!.claim });
  const reached = rows.map((row) => ({
    ...row,
    // 主题页上网页的线平时不画；这里只有这一条的几处，都画
    site: false,
    facets: row.site ? facets.filter((one) => one.notes.some((note) => checked(note).includes(row.key))).map((one) => one.id) : row.key === item ? [WHOSE] : [],
  }));
  const asked = picked === null ? [] : checked(picked), at = asked.length ? facets.find((one) => one.notes.includes(picked!))?.id : WHOSE;
  return { box: vineBox(page, rows, artLeft), scene: vineScene(reached, facets, artLeft, new Set(asked.length ? asked : [item]), at ?? null, vineInks()) };
}

export const paintVine = (canvas: HTMLCanvasElement, { box, scene }: Drawn) => paint(vinePen(canvas, box), scene);

/** 线从来源一根根长到纸上；now 是现在该画成什么样，路上变了照新的接着长。交回半路停下用的 */
export function growVine(canvas: HTMLCanvasElement, now: () => Drawn | null, done: () => void): () => void {
  const lasts = tokenMs('--t-walk'), began = performance.now();
  let made: { of: Drawn; tween: Tween } | null = null, frame = 0;
  const step = (time: number) => {
    const drawn = now(), t = Math.min(1, Math.max(0, time - began) / lasts);
    if (!drawn || t >= 1) return done();
    if (made?.of !== drawn) made = { of: drawn, tween: tween(EMPTY_SCENE, drawn.scene, { enter: 'grow' }) };
    made.tween.draw(vinePen(canvas, drawn.box), t, window.devicePixelRatio || 1);
    frame = requestAnimationFrame(step);
  };
  if (reducedMotion()) done();
  else step(began);
  return () => cancelAnimationFrame(frame);
}

/** 理由再多，这么久也都起步了（毫秒） */
const LONGEST = 800;

/** 走进来：纸先放好，右边的线一根接一根牵出去，理由跟着落下来 */
export function settleIn(page: HTMLElement): void {
  const easing = tokenText('--ease-out'), quick = tokenMs('--t-swap'), step = tokenMs('--t-control');
  animate(page.querySelector('.tp-art')!, [{ opacity: 0 }, { opacity: 1 }], { duration: step, easing });
  const reasons = [...page.querySelectorAll<HTMLElement>('.or-notes > .or-note')].sort((a, b) => a.offsetTop - b.offsetTop);
  // 一条接一条；条数多的靠紧一点，不让人等
  const apart = Math.min(quick / 2, LONGEST / Math.max(1, reasons.length));
  reasons.forEach((reason, i) => {
    const delay = step + i * apart, thread = page.querySelector(`.or-wires [data-note="${reason.dataset.note}"]`);
    const from = { opacity: 0, transform: 'translateX(-6px)' };
    animate(reason, [from, { opacity: 1, transform: 'none' }], { duration: step, delay: delay + quick, easing, fill: 'backwards' });
    if (!thread) return;
    animate(thread.querySelector('path')!, [{ strokeDasharray: '0 1' }, { strokeDasharray: '1 0' }], { duration: step, delay, easing, fill: 'backwards' });
    animate(thread.querySelector('circle')!, [{ opacity: 0 }, { opacity: 1 }], { duration: quick, delay: delay + quick, fill: 'backwards' });
  });
}
