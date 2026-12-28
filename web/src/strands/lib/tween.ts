// 从一页走到另一页：前后两幕（scene.ts）里，同一根线、同一片叶子从旧位置走到新位置；对不上的，从它归的那一层分出来，或者并回去。
// 分两步：pairUp 先定好每样东西从哪来、到哪去（纯计算，有检查守着），tween 照它画第几成的样子。
import { mix, type Path } from './curve';
import { drawDot, drawLeaf, strandPen, type Canvas } from './draw';
import { drawLetters, pairLetters, type Letter, type LetterPair } from './letters';
import type { Dot, Ink, Leaf, Moment, Scene, Strand } from './scene';

export type Point = readonly [number, number];

export interface Move {
  /** 走掉的退到哪、新来的从哪来：照走进去的那一点放大以后的位置。不给就原地淡掉、原地淡进来 */
  away?: (x: number, y: number) => Point;
  /** 前一页没有的线怎么来：grow 从头长出来，away 从外面聚拢，fade 淡进来 */
  enter?: 'grow' | 'away' | 'fade';
  /** 先后起步错开多少（0 到 1） */
  spread?: number;
  /** 老的那些在前几成时间里就站定，后面留给新长的 */
  settle?: number;
  /** 前后两页都写着的名字：一个字一个字飞过去 */
  letters?: readonly (readonly [readonly Letter[], readonly Letter[]])[];
}

/** 一根线怎么走。move 走过去；split 从别的线里分出来；merge 并进别的线；leave 走掉；grow 长出来；arrive 从外面来 */
export type How = 'move' | 'split' | 'merge' | 'leave' | 'grow' | 'arrive';

export interface StrandPair {
  how: How;
  from: Strand;
  to: Strand;
  start: Path;
  end: Path;
  /** 晚多少起步（0 到 spread） */
  delay: number;
  grow?: Moment;
}

/** 叶子和点怎么走：quick 是走掉的，走快一点；pop 是在这一段时间里长出来 */
export interface SpotPair<T> {
  from: T;
  to: T;
  delay: number;
  quick?: true;
  pop?: Moment;
}

export interface Pairs {
  strands: readonly StrandPair[];
  leaves: readonly SpotPair<Leaf>[];
  dots: readonly SpotPair<Dot>[];
}

const SPREAD = 0.22;
/** 长出来的默认在这一段时间里 */
const GROWING: Moment = [0.12, 1];

const herds = (strands: readonly Strand[]): Map<string, Strand[]> => {
  const by = new Map<string, Strand[]>();
  for (const strand of strands) {
    for (const kin of strand.kin) {
      const herd = by.get(kin);
      if (herd) herd.push(strand);
      else by.set(kin, [strand]);
    }
  }
  for (const [kin, herd] of by) {
    const lit = herd.filter((strand) => strand.lit);
    if (lit.length) by.set(kin, lit);
  }
  return by;
};

/** to 里每根线从 from 的哪一根来：先找一模一样的；没有就从细到粗找归同一层的，照次序匀着分 */
export function origins(from: readonly Strand[], to: readonly Strand[]): Map<Strand, Strand> {
  const same = new Map(from.map((strand) => [strand.key, strand]));
  const before = herds(from);
  const place = new Map<Strand, Map<string, number>>();
  for (const [kin, herd] of herds(to)) {
    herd.forEach((strand, i) => {
      const spot = place.get(strand) ?? new Map<string, number>();
      place.set(strand, spot.set(kin, i / herd.length));
    });
  }
  const out = new Map<Strand, Strand>();
  for (const strand of to) {
    const twin = same.get(strand.key);
    if (twin) {
      out.set(strand, twin);
      continue;
    }
    for (const kin of strand.kin) {
      const herd = before.get(kin);
      if (!herd) continue;
      out.set(strand, herd[Math.floor((place.get(strand)?.get(kin) ?? 0) * herd.length)]!);
      break;
    }
  }
  return out;
}

function pairStrands(from: Scene, to: Scene, { away, enter = 'grow', spread = SPREAD }: Move): StrandPair[] {
  const pushed = (path: Path): Path => {
    if (!away) return path;
    const out = new Float64Array(path.length);
    for (let i = 0; i < path.length; i += 2) {
      const [x, y] = away(path[i]!, path[i + 1]!);
      out[i] = x;
      out[i + 1] = y;
    }
    return out;
  };
  const source = origins(from.strands, to.strands);
  const target = origins(to.strands, from.strands);
  const last = Math.max(1, to.strands.length - 1);
  const taken = new Set<Strand>();
  const coming = to.strands.map((strand, i): StrandPair => {
    const delay = spread * (strand.order ?? i / last);
    const old = source.get(strand);
    if (old) {
      const how: How = taken.has(old) ? 'split' : 'move';
      taken.add(old);
      return { how, from: old, to: strand, start: old.path, end: strand.path, delay };
    }
    const still = { from: strand, to: strand, start: strand.path, end: strand.path };
    if (enter === 'grow' || strand.grow) return { how: 'grow', ...still, delay, grow: strand.grow ?? GROWING };
    return { how: 'arrive', ...still, start: enter === 'away' ? pushed(strand.path) : strand.path, delay: 0 };
  });
  const going = from.strands
    .filter((strand) => !taken.has(strand))
    .map((strand): StrandPair => {
      const into = target.get(strand);
      if (into) return { how: 'merge', from: strand, to: into, start: strand.path, end: into.path, delay: spread * (into.order ?? 0.5) };
      return { how: 'leave', from: strand, to: strand, start: strand.path, end: pushed(strand.path), delay: 0 };
    });
  // 走掉的先画，压在底下
  return [...going, ...coming];
}

function pairLeaves(from: Scene, to: Scene, { away, enter = 'grow', spread = SPREAD }: Move): SpotPair<Leaf>[] {
  const index = (leaves: readonly Leaf[]) => {
    const over = new Map<string, Leaf>();
    for (const leaf of leaves) for (const key of leaf.under) if (!over.has(key)) over.set(key, leaf);
    return { own: new Map(leaves.map((leaf) => [leaf.key, leaf])), over };
  };
  // 自己、上一层的、下一层的，谁在就跟谁走
  const near = (leaf: Leaf, { own, over }: ReturnType<typeof index>) =>
    own.get(leaf.key) ?? leaf.under.map((key) => own.get(key)).find((found) => found !== undefined) ?? over.get(leaf.key);
  const [before, after] = [index(from.leaves), index(to.leaves)];
  const out: SpotPair<Leaf>[] = [];
  for (const leaf of from.leaves) {
    if (after.own.has(leaf.key)) continue;
    const into = near(leaf, after);
    if (into) {
      out.push({ from: leaf, to: { ...into, alpha: 0 }, delay: 0 });
      continue;
    }
    const [x, y] = away?.(leaf.x, leaf.y) ?? [leaf.x, leaf.y];
    out.push({ from: leaf, to: { ...leaf, x, y, alpha: 0 }, delay: 0, quick: true });
  }
  const count = Math.max(1, to.leaves.length);
  to.leaves.forEach((leaf, i) => {
    const old = near(leaf, before);
    if (old) {
      out.push({ from: old, to: leaf, delay: spread * (leaf.order ?? i / Math.max(1, count - 1)) });
    } else if (enter === 'away' && away) {
      const [x, y] = away(leaf.x, leaf.y);
      out.push({ from: { ...leaf, x, y, alpha: 0 }, to: leaf, delay: 0 });
    } else {
      out.push({ from: { ...leaf, radius: 0, turn: leaf.turn - 24 }, to: leaf, delay: 0, pop: leaf.grow ?? [0.5 + 0.3 * (i / count), 1] });
    }
  });
  return out;
}

function pairDots(from: Scene, to: Scene, { away, enter = 'grow' }: Move): SpotPair<Dot>[] {
  const before = new Map(from.dots.map((dot) => [dot.key, dot]));
  const after = new Set(to.dots.map((dot) => dot.key));
  const pushed = (dot: Dot): Dot => {
    const [x, y] = away?.(dot.x, dot.y) ?? [dot.x, dot.y];
    return { ...dot, x, y, alpha: 0 };
  };
  return [
    ...from.dots.filter((dot) => !after.has(dot.key)).map((dot) => ({ from: dot, to: pushed(dot), delay: 0, quick: true as const })),
    ...to.dots.map((dot) => {
      const old = before.get(dot.key);
      if (old) return { from: old, to: dot, delay: 0 };
      return { from: enter === 'away' ? pushed(dot) : { ...dot, alpha: 0 }, to: dot, delay: 0, ...(dot.grow ? { pop: dot.grow } : {}) };
    }),
  ];
}

export const pairUp = (from: Scene, to: Scene, move: Move = {}): Pairs => ({
  strands: pairStrands(from, to, move),
  leaves: pairLeaves(from, to, move),
  dots: pairDots(from, to, move),
});

// ————— 快慢：起步利落，落定时慢下来 —————
const TABLE = (() => {
  const [x1, y1, x2, y2] = [0.45, 0.02, 0.09, 1];
  const at = (m: number, a: number, b: number) => 3 * (1 - m) * (1 - m) * m * a + 3 * (1 - m) * m * m * b + m * m * m;
  return Float32Array.from({ length: 1025 }, (_, i) => {
    let [low, high] = [0, 1];
    for (let round = 0; round < 24; round++) {
      const middle = (low + high) / 2;
      if (at(middle, x1, x2) < i / 1024) low = middle;
      else high = middle;
    }
    return i === 0 ? 0 : i === 1024 ? 1 : at((low + high) / 2, y1, y2);
  });
})();

export function ease(t: number): number {
  const at = Math.max(0, Math.min(1, t)) * 1024;
  const i = Math.floor(at);
  return i >= 1024 ? 1 : mix(TABLE[i]!, TABLE[i + 1]!, at - i);
}

const within = (t: number, [start, end]: Moment) => Math.max(0, Math.min(1, (t - start) / (end - start)));

const blended: [number, number, number] = [0, 0, 0];
/** 两种颜色之间。同一种颜色、走到头了直接给，不现算；给出的这一份下一次调用会盖掉 */
function blend(from: Ink, to: Ink, t: number): Ink {
  if (from === to || t >= 1) return to;
  blended[0] = mix(from[0], to[0], t);
  blended[1] = mix(from[1], to[1], t);
  blended[2] = mix(from[2], to[2], t);
  return blended;
}

export interface Tween {
  /** 画第 t 成的样子（0 到 1）。画布先清空，坐标照网页的算 */
  draw(ctx: Canvas, t: number, ratio: number): void;
}

/** 走到第 e 成时，这根线多淡 */
function alphaOf({ how, from, to }: StrandPair, e: number, t: number): number {
  switch (how) {
    case 'move':
      return mix(from.alpha, to.alpha, e);
    case 'split':
      return to.alpha * Math.min(1, e * 2.6);
    case 'merge':
      return e >= 1 ? 0 : from.alpha * (1 - Math.max(0, e * 2.2 - 1.2));
    case 'leave':
      return from.alpha * (1 - ease(t * 2.4));
    default:
      return to.alpha * e;
  }
}

export function tween(from: Scene, to: Scene, move: Move = {}): Tween {
  const { spread = SPREAD, settle = 1 } = move;
  const { strands, leaves, dots } = pairUp(from, to, move);
  const words: LetterPair[] = (move.letters ?? []).flatMap(([a, b]) => pairLetters(a, b));
  const now = new Float64Array((to.strands[0] ?? from.strands[0])?.path.length ?? 0);
  const at = (t: number, delay: number) => ease((t / settle - delay) / (1 - spread));

  return {
    draw(ctx, t, ratio) {
      ctx.lineJoin = 'bevel';
      const pen = strandPen(ctx);
      for (const pair of strands) {
        const { how, from: a, to: b, start, end, delay } = pair;
        if (how === 'grow') {
          pen.draw(end, b.ink, b.width, b.alpha, ease(within(t, pair.grow!)), b.stem);
          continue;
        }
        const e = how === 'leave' ? ease(t * 1.5) : at(t, delay);
        const alpha = alphaOf(pair, e, t);
        if (alpha <= 0) continue;
        if (e >= 1) {
          pen.draw(end, b.ink, b.width, alpha, 1, b.stem);
          continue;
        }
        for (let i = 0; i < now.length; i++) now[i] = start[i]! + (end[i]! - start[i]!) * e;
        pen.draw(now, blend(a.ink, b.ink, e), mix(a.width, b.width, e), alpha, 1, b.stem);
      }
      pen.lift();
      for (const { from: a, to: b, delay, quick, pop } of leaves) {
        const e = pop ? ease(within(t, pop)) : quick ? ease(t * 1.5) : at(t, delay);
        drawLeaf(ctx, {
          x: mix(a.x, b.x, e),
          y: mix(a.y, b.y, e),
          radius: mix(a.radius, b.radius, e),
          turn: mix(a.turn, b.turn, e),
          fill: blend(a.fill, b.fill, e),
          edge: b.edge ?? a.edge,
          vein: mix(a.vein, b.vein, e),
          alpha: mix(a.alpha, b.alpha, quick ? ease(t * 2.4) : e),
        });
      }
      const settled = ease(t / settle);
      for (const { from: a, to: b, quick, pop } of dots) {
        const e = pop ? ease(within(t, pop)) : settled;
        drawDot(ctx, {
          x: mix(a.x, b.x, e),
          y: mix(a.y, b.y, e),
          radius: mix(a.radius, b.radius, e),
          fill: blend(a.fill, b.fill, e),
          edge: b.edge ?? a.edge,
          alpha: mix(a.alpha, b.alpha, quick ? ease(t * 2.6) : e),
        });
      }
      ctx.globalAlpha = 1;
      if (words.length) drawLetters(ctx, words, (delay) => ease((t / settle - delay) / 0.84), ratio);
    },
  };
}
