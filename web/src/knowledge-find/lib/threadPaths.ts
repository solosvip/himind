// 从树上的叶子引到右边主题名前面的那几根线（定稿 走向一.html）。同一根茎上的几片叶子，线出来走一小段就并成一股、挨着走，
// 快到右栏了再一根根散开，各落到自己的名字前面，谁在上谁在下照右边名字的先后；只有一片叶子的茎一根线。
// 路上写着的名字整股一起绕：从哪边过 passSides.ts 定，怎么弯 softRuler.ts 管。只有计算。
import { clamp, mix } from '../../strands';
import { ASIDE, passSides, type Bar } from './passSides';
import { settle, STIFF } from './softRuler';

export type Point = readonly [x: number, y: number];

/** 一根线从哪片叶子到哪个名字前面 */
export interface Thread {
  from: Point;
  to: Point;
}

/** 一股里两根隔多远 */
export const GAP = 2;
/** 出了叶子走多远并成一股：占全程的几成，最多、最少这么远（名字挨着叶子的赶在它前面并好） */
const GATHER = { share: 0.3, most: 76, least: 24 };
/** 起头先往上拱多高；路短的照它的长短拱得矮 */
const LIFT = { most: 26, share: 0.07 };
/** 一根线离名字前面多远离开那一股：至少 near，和那一股高低差得越多走得越早，最早走到全程的几成 */
const LEAVE = { near: 90, reach: 0.8, share: 0.52 };
/** 离名字上下至少这么远；别的股让过的地方再多让多少（一股里挨着走的那几根不另算） */
const CLEAR = 9;
const APART = 5;
/** 线离名字的边这么近算贴着它走；再远这么多就不算了 */
const NEAR = 30;
/** 换先后时一根比一根晚，晚掉这一段的几成：起落小的多晚一点，起落大的也至少晚 least（防：几根在一个点上交叉成一个结） */
const SLIP = { least: 0.2, most: 0.45 };
/** 散开以后压在名字上，压得越深越费 */
const HIT = 0.08;
/** 每隔多远定一次高低 */
const SPACING = 12;

const ease = (t: number) => {
  const s = clamp(t, 0, 1);
  return s * s * (3 - 2 * s);
};

/** 没有名字挡着时怎么走：横着走到几成，高低走到哪；起头先往上拱 lift 那么高 */
const free = ([x0, y0]: Point, [x1, y1]: Point, lift: number) => (x: number) => {
  const t = clamp((x - x0) / (x1 - x0), 0, 1);
  return mix(y0, y1, ease(t)) - lift * Math.sin(Math.PI * Math.min(1, t * 1.6)) * (1 - t);
};

/** 从 from 起隔 step 一个点，线在这些点上定高低 */
interface Grid {
  from: number;
  step: number;
  xs: readonly number[];
}

function gridOf(from: number, to: number): Grid {
  const count = clamp(Math.round((to - from) / SPACING) + 1, 8, 120);
  const step = (to - from) / (count - 1);
  return { from, step, xs: Array.from({ length: count }, (_, k) => from + step * k) };
}

/** 一根线走到 x 那儿多高 */
function heightAt({ from, step }: Grid, line: readonly number[], x: number): number {
  const u = clamp((x - from) / step, 0, line.length - 1);
  const k = Math.min(Math.floor(u), line.length - 2);
  return mix(line[k]!, line[k + 1]!, u - k);
}

/** 每个名字上头、底下已经让给前面几股多高 */
type Taken = Map<Bar, readonly [above: number, below: number]>;

/** 名字占着的地方：上下留出空，加上让给别的股的，再加自己这一股的半宽 */
function widen(bar: Bar, taken: Taken, half: number): Bar {
  const [above, below] = taken.get(bar) ?? [0, 0];
  return { ...bar, top: bar.top - CLEAR - above - half, bottom: bar.bottom + CLEAR + below + half };
}

/** 这根线压进这一块多深；没碰上的不大于零 */
function depth(bar: Bar, grid: Grid, line: readonly number[]): number {
  const ys = [bar.left - ASIDE, (bar.left + bar.right) / 2, bar.right + ASIDE].map((x) => heightAt(grid, line, x));
  return Math.min(Math.max(...ys) - bar.top, bar.bottom - Math.min(...ys));
}

/** 这么走弯得费不费劲：坡越陡、拐得越急越费 */
function effort(line: readonly number[], step: number): number {
  let sum = 0;
  for (let k = 1; k < line.length; k++) {
    const rise = line[k]! - line[k - 1]!;
    sum += rise ** 2 / step;
    if (k > 1) sum += (STIFF ** 2 * (rise - line[k - 1]! + line[k - 2]!) ** 2) / step ** 3;
  }
  return sum;
}

/** 整股当一根粗线走：绕过 whole 这几个名字（已经留了空）。bundled 是一股几根的，单根的走到自己的名字前面 */
function coreOf(grid: Grid, start: Point, aim: Point, whole: readonly Bar[], bundled: boolean): number[] {
  const lift = Math.min(LIFT.most, (aim[0] - start[0]) * LIFT.share);
  const sides = passSides(free(start, aim, lift), start[0], aim[0], whole);
  // 一股的：绕过最后一个名字以后接着走它那个高度，不拐回去，等到散开
  const end = bundled ? whole.reduce((y, bar, i) => (sides[i]! < 0 ? Math.min(y, bar.top) : Math.max(y, bar.bottom)), aim[1]) : aim[1];
  const line = grid.xs.map(free(start, [aim[0], end], bundled && sides[0] === 1 ? 0 : lift));
  const pushes = whole.map((bar, i) => ({ ...bar, above: sides[i]! < 0 ? 1 : 0 }));
  settle([line], grid.from, grid.step, pushes, 0, false);
  return line;
}

/** 一根线：在整股里偏 off 那么多走到 leave，从那儿起拐向自己的名字 */
const branch = (grid: Grid, core: readonly number[], off: number, leave: number, [x1, y1]: Point) =>
  grid.xs.map((x, k) => mix(core[k]! + off, y1, ease((x - leave) / (x1 - leave))));

/** 整股一起绕前面几个名字、每根在哪儿离开：从一个都不绕起挨个试，弯得最省、离开以后压字最少的那一种 */
function partWays(
  grid: Grid,
  start: Point,
  aim: Point,
  threads: readonly Thread[],
  offs: readonly number[],
  names: readonly Bar[],
  taken: Taken,
): { core: number[]; leaves: number[] } {
  const [x0, x1] = [start[0], aim[0]];
  const half = Math.max(...offs);
  let best: { cost: number; core: number[]; leaves: number[] } | undefined;
  for (let few = 0; few <= names.length; few++) {
    const whole = names.slice(0, few).map((bar) => widen(bar, taken, half));
    const core = coreOf(grid, start, aim, whole, true);
    const level = core.at(-1)!;
    // 得过了一起绕的最后一个名字才散
    const after = few ? names[few - 1]!.right + ASIDE : x0;
    const leaves = threads.map(({ to }, i) => {
      const early = Math.min(LEAVE.share * (x1 - x0), LEAVE.near + LEAVE.reach * Math.abs(to[1] - level - offs[i]!));
      return Math.min(x1 - 8, Math.max(after, x1 - early));
    });
    const rest = names.slice(few);
    const split = Math.min(...leaves);
    // 还没散开就碰上的名字得整股绕：漏了它的这一种不算
    if (rest.some((bar) => bar.left - ASIDE < split && depth(widen(bar, taken, half), grid, core) > 0.5)) continue;
    let cost = 0;
    threads.forEach(({ to }, i) => {
      const line = branch(grid, core, offs[i]!, leaves[i]!, to);
      cost += effort(line, grid.step);
      for (const bar of rest) {
        const deep = depth(widen(bar, taken, 0), grid, line);
        if (deep > 0) cost += HIT * deep ** 2 + 4 * deep;
      }
    });
    if (!best || cost < best.cost) best = { cost, core, leaves };
  }
  return best!;
}

/** 散开那一段（从 split 起）：还碰得上的名字每根自己挑从哪边过，几根照先后一起让开，一根也不交叉。lines 原地改 */
function fanOut(grid: Grid, lines: number[][], split: number, names: readonly Bar[], taken: Taken): void {
  const first = clamp(grid.xs.findIndex((x) => x >= split), 0, grid.xs.length - 6);
  const tail: Grid = { from: grid.xs[first]!, step: grid.step, xs: grid.xs.slice(first) };
  const rest = names.filter((bar) => bar.right + ASIDE > tail.from).map((bar) => widen(bar, taken, 0));
  const tails = lines.map((line) => line.slice(first));
  const sides = tails.map((line) => passSides((x) => heightAt(tail, line, x), tail.from, grid.xs.at(-1)!, rest));
  const pushes = rest.map((bar, k) => ({ ...bar, above: sides.filter((one) => one[k]! < 0).length }));
  settle(tails, tail.from, tail.step, pushes, GAP, true);
  tails.forEach((line, i) => {
    // 下面的不许高过上面的
    if (i > 0) line.forEach((y, k) => (line[k] = Math.max(y, tails[i - 1]![k]!)));
    lines[i]!.splice(first, line.length, ...line);
  });
}

/** 这一股贴着哪个名字走了：记下来，后面的股多让一点（防：几股叠成一根，看不出谁是谁的） */
function take(names: readonly Bar[], taken: Taken, heights: (x: number) => readonly number[]): void {
  const close = (y: number, edge: number) => clamp(2 - Math.abs(y - edge) / NEAR, 0, 1);
  /** 贴着同一边走的几根占多宽：头一根让开 APART，挨着它的只多一个 GAP */
  const wide = (all: readonly number[]) => {
    const most = Math.max(0, ...all);
    return APART * most + GAP * (all.reduce((sum, one) => sum + one, 0) - most);
  };
  for (const bar of names) {
    const { top, bottom } = widen(bar, taken, 0);
    const middle = (bar.top + bar.bottom) / 2;
    const ys = heights((bar.left + bar.right) / 2);
    const [above, below] = taken.get(bar) ?? [0, 0];
    const over = ys.filter((y) => y < middle).map((y) => close(y, top));
    const under = ys.filter((y) => y >= middle).map((y) => close(y, bottom));
    taken.set(bar, [above + wide(over), below + wide(under)]);
  }
}

/** 摊平成画线用的一串数 */
const flat = (points: readonly Point[]) => points.flatMap(([x, y]) => [x, y]);

/** 一根茎上的一股。threads 照名字的先后从上到下 */
function strandOf(threads: readonly Thread[], bars: readonly Bar[], taken: Taken, view: readonly [top: number, bottom: number]): number[][] {
  const count = threads.length;
  const x0 = Math.max(...threads.map((one) => one.from[0]));
  const x1 = threads[0]!.to[0];
  const grid = gridOf(x0, x1);
  const names = bars.filter((bar) => bar.left > x0 && bar.right < x1).sort((a, b) => a.left + a.right - b.left - b.right);
  if (count === 1) {
    const { from, to } = threads[0]!;
    const whole = names.map((bar) => widen(bar, taken, 0));
    const line = coreOf(grid, from, to, whole, false);
    take(names, taken, (x) => [heightAt(grid, line, x)]);
    return [flat([from, ...grid.xs.slice(1, -1).map((x, k): Point => [x, line[k + 1]!]), to])];
  }
  const offs = threads.map((_, i) => (i - (count - 1) / 2) * GAP);
  const start: Point = [x0, threads.reduce((sum, one) => sum + one.from[1], 0) / count];
  // 整股朝叶子那个高度平着走；几个名字都在上头的只往上走，都在底下的只往下走
  const ends = [threads[0]!, threads[count - 1]!].map(({ to }) => clamp(to[1], view[0], view[1]));
  const aim: Point = [x1, clamp(start[1], ends[0]!, ends[1]!)];
  const { core, leaves } = partWays(grid, start, aim, threads, offs, names, taken);
  const split = Math.min(...leaves);
  const lines = threads.map(({ to }, i) => branch(grid, core, offs[i]!, leaves[i]!, to));
  fanOut(grid, lines, split, names, taken);
  /** 第 i 根走到 x 那儿在哪：并着走的时候照垂直方向错开，走得陡的地方几根不挤成一根 */
  const beside = (i: number, x: number): Point => {
    const y = heightAt(grid, lines[i]!, x);
    if (x >= split) return [x, y];
    const slope = (heightAt(grid, core, x + 6) - heightAt(grid, core, x - 6)) / 12;
    const across = 1 / Math.hypot(1, slope);
    const fade = clamp((split - x) / 40, 0, 1);
    return [x - offs[i]! * slope * across * fade, y - offs[i]! + offs[i]! * mix(1, across, fade)];
  };
  const gathered = gather(threads, grid, names, taken, (i, x) => heightAt(grid, lines[i]!, x));
  take(names, taken, (x) => lines.map((line) => heightAt(grid, line, x)));
  return threads.map(({ from, to }, i) => {
    const inner = grid.xs.filter((x) => x > from[0] + grid.step / 2 && x < x1 - grid.step / 2);
    const points = inner.map((x): Point => {
      const [bx, by] = beside(i, x);
      const part = gathered(i, x);
      return [mix(x, bx, part), mix(from[1], by, part)];
    });
    return flat([from, ...points, to]);
  });
}

/**
 * 从各自的叶子并过来：回「第 i 根走到 x 那儿并进去几成」。叶子的高低和名字的先后对不上的，就在这一小段里换完：
 * 往人多的那一边去的先走，一根比一根晚
 */
function gather(threads: readonly Thread[], grid: Grid, names: readonly Bar[], taken: Taken, height: (i: number, x: number) => number) {
  const x0 = grid.from;
  const reach = clamp((grid.xs.at(-1)! - x0) * GATHER.share, GATHER.least, GATHER.most);
  // 名字挨着叶子的：有叶子得翻过它才到得了那一股的高度，就赶在它前面并好
  const block = names.find((bar) => {
    const { top, bottom } = widen(bar, taken, 0);
    const over = height(0, (bar.left + bar.right) / 2) < (bar.top + bar.bottom) / 2;
    return threads.some(({ from }) => (over ? from[1] > top : from[1] < bottom));
  });
  const end = x0 + clamp(block ? block.left - ASIDE - x0 : reach, GATHER.least, reach);
  const rising = threads.map(({ from }, i) => height(i, end) < from[1]);
  const ups = [...threads.keys()].filter((i) => rising[i]);
  const downs = [...threads.keys()].filter((i) => !rising[i]).reverse();
  const queue = ups.length >= downs.length ? [...ups, ...downs] : [...downs, ...ups];
  const travel = Math.max(...threads.map(({ from }, i) => Math.abs(height(i, end) - from[1])));
  return (i: number, x: number) => {
    const span = end - threads[i]!.from[0];
    const slip = clamp(1 - (1.4 * travel) / span, SLIP.least, SLIP.most);
    const begin = threads[i]!.from[0] + span * slip * (queue.indexOf(i) / (threads.length - 1));
    return ease((x - begin) / (span * (1 - slip)));
  };
}

/**
 * groups 是一根茎一组；bars 是树上写着的名字；view 是树那一块从哪到哪（右边滚出去的行不把整股扯出去）。
 * 回的线和给的一一对上，各是一串摊平的点
 */
export function threadPaths(groups: readonly (readonly Thread[])[], bars: readonly Bar[], view: readonly [top: number, bottom: number]): number[][][] {
  const taken: Taken = new Map();
  return groups.map((group) => {
    const order = [...group.keys()].sort((a, b) => group[a]!.to[1] - group[b]!.to[1]);
    const paths = strandOf(order.map((i) => group[i]!), bars, taken, view);
    return group.map((_, i) => paths[order.indexOf(i)]!);
  });
}
