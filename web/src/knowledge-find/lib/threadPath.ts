// 从树上一片叶子引到右边一个主题名前面的线（定稿 走向一.html）：横着缓缓过去，路上有写着的名字就从它上头或底下让开。
// 先定每个名字从哪边过（passSides.ts），再让：像一把软尺，名字是一只只手，只往外推、不往回拉，整根跟着弯，不在名字边上折一下。只有计算。
import { clamp, mix, pointOn, POINTS } from '../../strands';
import { ASIDE, passSides, type Bar, type Pass, type Passed } from './passSides';

type Point = readonly [x: number, y: number];

/** 起头先往上拱多高 */
const LIFT = 26;
/** 软尺多硬：让开一个名字，前后大约这么远都跟着弯 */
const STIFF = 50;
/** 每只手轮着推，最多推这么多遍；一遍下来都没推动这么多就停 */
const ROUNDS = 60;
const STILL = 0.01;
/** 两头钉住的劲 */
const PINNED = 1e6;
/** 离名字的边这么近，算贴着它走的一根；再远这么多就不算了 */
const NEAR = 30;

const LAST = POINTS - 1;

/** 没有名字挡着时怎么走：横着走到几成，高低走到哪 */
const free = ([x0, y0]: Point, [x1, y1]: Point) => (x: number) => {
  const t = clamp((x - x0) / (x1 - x0), 0, 1);
  return mix(y0, y1, t * t * (3 - 2 * t)) - LIFT * Math.sin(Math.PI * Math.min(1, t * 1.6)) * (1 - t);
};

/** 软尺上第 j 点被推一下，第 i 点跟着动多少（[i][j]）。两头钉着，到右头时放平；列成方程，消元求逆 */
function gives(bend: number): number[][] {
  const rows = Array.from({ length: POINTS }, (_, i) => Array.from({ length: POINTS * 2 }, (_, j): number => (j === POINTS + i ? 1 : 0)));
  /** 从第 at 点起，这几点挪的照 parts 加起来，离零越远越费劲 */
  const hold = (at: number, parts: readonly number[], weight: number) =>
    parts.forEach((a, i) => parts.forEach((b, j) => (rows[at + i]![at + j]! += weight * a * b)));
  hold(0, [1], PINNED);
  hold(LAST, [1], PINNED);
  hold(LAST - 1, [1, -1], 2 * bend);
  for (let i = 0; i < LAST; i++) hold(i, [-1, 1], 1);
  for (let i = 1; i < LAST; i++) hold(i - 1, [1, -2, 1], bend);
  rows.forEach((row, i) => {
    const pivot = row[i]!;
    row.forEach((value, j) => (row[j] = value / pivot));
    rows.forEach((other, r) => {
      const times = other[i]!;
      if (r !== i && times) row.forEach((value, j) => (other[j]! -= times * value));
    });
  });
  return rows.map((row) => row.slice(POINTS));
}

/** 只有第 k 点抬起来的线：拿它量得出，画出来的线上一处，每个点各占多少 */
const SINGLE = Array.from({ length: POINTS }, (_, k) => Array.from({ length: POINTS * 2 }, (_, i) => (i === k * 2 + 1 ? 1 : 0)));

/** 一只手：按在画出来的线上一处（从第 at 点起四个点各占 parts），推一下整根各动 moves，自己那儿动 own；force 是已经使了多大劲 */
interface Hand {
  at: number;
  parts: number[];
  out: -1 | 1;
  edge: number;
  moves: number[];
  own: number;
  force: number;
}

/** 把线推开：ys 是每个点的高低，x0、step 是第一个点在哪、隔多远一个 */
function push(ys: number[], passes: readonly Pass[], x0: number, step: number): void {
  const give = gives((STIFF / step) ** 2);
  const sum = (parts: readonly number[], at: number, of: readonly number[]) => parts.reduce((all, part, k) => all + part * of[at + k]!, 0);
  const hands = passes.flatMap(({ bar, out, edge }) =>
    [bar.left - ASIDE, (bar.left + bar.right) / 2, bar.right + ASIDE].map((x): Hand => {
      const i = clamp(Math.floor((x - x0) / step), 0, LAST - 1);
      const at = clamp(i - 1, 0, POINTS - 4);
      const parts = [0, 1, 2, 3].map((k) => pointOn(SINGLE[at + k]!, i, (x - x0) / step - i)[1]);
      const moves = give.map((row) => out * sum(parts, at, row));
      return { at, parts, out, edge, moves, own: out * sum(parts, at, moves), force: 0 };
    }),
  );
  for (let n = 0; n < ROUNDS; n++) {
    let most = 0;
    for (const hand of hands) {
      const { at, parts, out, edge, moves, own, force } = hand;
      const more = Math.max(-force, (out * (edge - sum(parts, at, ys))) / own);
      if (!more) continue;
      hand.force += more;
      moves.forEach((move, i) => (ys[i]! += more * move));
      most = Math.max(most, Math.abs(more * own));
    }
    if (most < STILL) return;
  }
}

/** 一条线的骨架（POINTS 个点摊平）。bars 是写着的名字；几条线一起画时共用一个 passed，几根一起绕过同一个名字的就错开 */
export function threadPath(from: Point, to: Point, bars: readonly Bar[], passed: Passed = new Map()): number[] {
  const [x0, x1] = [from[0], to[0]];
  const inWay = bars.filter((bar) => bar.left > x0 && bar.right < x1).sort((a, b) => a.left + a.right - b.left - b.right);
  const step = (x1 - x0) / LAST;
  const home = free(from, to);
  const ys = Array.from({ length: POINTS }, (_, i) => home(x0 + step * i));
  const passes = passSides(home, x0, x1, inWay, passed);
  if (passes.length) push(ys, passes, x0, step);
  for (const { bar, out, edge } of passes) {
    const at = ((bar.left + bar.right) / 2 - x0) / step;
    const i = clamp(Math.floor(at), 0, LAST - 1);
    const close = clamp(2 - Math.abs(mix(ys[i]!, ys[i + 1]!, at - i) - edge) / NEAR, 0, 1);
    const [above, below] = passed.get(bar) ?? [0, 0];
    passed.set(bar, out < 0 ? [above + close, below] : [above, below + close]);
  }
  return ys.flatMap((y, i) => (i === 0 ? [...from] : i === LAST ? [...to] : [x0 + step * i, y]));
}
