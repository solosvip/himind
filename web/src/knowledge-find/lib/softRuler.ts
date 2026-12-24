// 软尺：一根线两头钉住，路上的名字是一只只手，只往外推、不往回拉，整根跟着弯，不在名字边上折一下。
// 一股里的几根一起推，挨着的两根至少隔开那么宽。只有计算。
import { clamp } from '../../strands';
import { ASIDE, type Bar } from './passSides';

/** 软尺多硬：让开一个名字，前后大约这么远都跟着弯 */
export const STIFF = 50;
/** 两头钉住的劲 */
const PINNED = 1e6;
/** 陡的地方弯起来省力（打几折照坡度算），坡一变照新的坡重算一遍 */
const SOFT = 2.5;
const TURNS = 2;
/** 每只手轮着推，最多推这么多遍；一遍下来都没推动这么多就停 */
const ROUNDS = 40;
const STILL = 0.02;

/** 一只手推的是哪个名字（top、bottom 已经把要空出来的算进去了）；一股从上到下数，前 above 根从它上头过，其余从底下过 */
export interface Push extends Bar {
  above: number;
}

/** 四个点各占几成（三次 B 样条上的一处） */
const weights = (t: number) => {
  const u = 1 - t;
  return [u ** 3 / 6, (3 * t ** 3 - 6 * t * t + 4) / 6, (-3 * t ** 3 + 3 * t * t + 3 * t + 1) / 6, t ** 3 / 6];
};

/** 画出来的线走到第 u 个点那儿，是从第 at 个点起四个点各占 parts 合起来的 */
function partsAt(count: number, u: number): { at: number; parts: number[] } {
  const i = clamp(Math.floor(u), 0, count - 2);
  const at = clamp(i - 1, 0, count - 4);
  const parts = [0, 0, 0, 0];
  weights(clamp(u - i, 0, 1)).forEach((weight, k) => (parts[clamp(i - 1 + k, 0, count - 1) - at]! += weight));
  return { at, parts };
}

/** 一把软尺照 ys 现在的坡有多硬；回一个函数：从第 at 点起按 parts 推一下，整根各动多少。右头放平，flatStart 时左头也放平 */
function ruler(ys: readonly number[], step: number, flatStart: boolean): (at: number, parts: readonly number[]) => Float64Array {
  const count = ys.length;
  const bend = (STIFF / step) ** 2;
  // 对称的带状矩阵：diag 是对角线，near、far 是往左一格、两格
  const [diag, near, far] = [new Float64Array(count), new Float64Array(count), new Float64Array(count)];
  const hold = (at: number, parts: readonly number[], weight: number) =>
    parts.forEach((part, i) => {
      diag[at + i]! += weight * part * part;
      if (i > 0) near[at + i]! += weight * part * parts[i - 1]!;
      if (i > 1) far[at + i]! += weight * part * parts[i - 2]!;
    });
  const slope = (i: number) => (ys[Math.min(count - 1, i + 1)]! - ys[Math.max(0, i)]!) / step;
  const soft = (p: number) => (1 + p * p) ** -SOFT;
  hold(0, [1], PINNED);
  hold(count - 1, [1], PINNED);
  hold(count - 2, [1, -1], 2 * bend * soft(slope(count - 2)));
  if (flatStart) hold(0, [1, -1], 2 * bend * soft(slope(0)));
  for (let i = 0; i < count - 1; i++) hold(i, [-1, 1], 1 / Math.hypot(1, slope(i)));
  for (let i = 1; i < count - 1; i++) hold(i - 1, [1, -2, 1], bend * soft((ys[i + 1]! - ys[i - 1]!) / (2 * step)));
  // 分解一次，之后每推一下只解两遍三角
  for (let i = 0; i < count; i++) {
    if (i > 1) {
      far[i]! /= diag[i - 2]!;
      near[i]! -= far[i]! * diag[i - 2]! * near[i - 1]!;
    }
    if (i > 0) {
      near[i]! /= diag[i - 1]!;
      diag[i]! -= near[i]! ** 2 * diag[i - 1]! + (i > 1 ? far[i]! ** 2 * diag[i - 2]! : 0);
    }
  }
  return (at, parts) => {
    const out = new Float64Array(count);
    parts.forEach((part, k) => (out[at + k] = part));
    for (let i = at; i < count; i++) out[i]! -= (i > 0 ? near[i]! * out[i - 1]! : 0) + (i > 1 ? far[i]! * out[i - 2]! : 0);
    for (let i = count - 1; i >= 0; i--) {
      out[i] = out[i]! / diag[i]! - (i + 1 < count ? near[i + 1]! * out[i + 1]! : 0) - (i + 2 < count ? far[i + 2]! * out[i + 2]! : 0);
    }
    return out;
  };
}

/** 一处要守住的：这几根在第 at 点起的这一处，照正负号合起来至少是 least */
interface Contact {
  on: readonly (readonly [line: number, sign: 1 | -1])[];
  at: number;
  parts: readonly number[];
  least: number;
  /** 使一份劲，每根各动多少、合起来在这一处动多少；force 是已经使了多大劲 */
  moves: readonly Float64Array[];
  own: number;
  force: number;
}

/** 把几根线推开名字、彼此推开：lines 是从上到下几根线在同一排点上的高低，原地改。第一个点在 from，隔 step 一个 */
export function settle(lines: number[][], from: number, step: number, pushes: readonly Push[], gap: number, flatStart: boolean): void {
  const count = lines[0]!.length;
  const home = lines.map((line) => [...line]);
  const contacts: Contact[] = [];
  const contact = (on: Contact['on'], at: number, parts: readonly number[], least: number) =>
    contacts.push({ on, at, parts, least, moves: [], own: 0, force: 0 });
  for (const push of pushes) {
    for (const x of [push.left - ASIDE, (push.left + push.right) / 2, push.right + ASIDE]) {
      if (x <= from + 1 || x >= from + step * (count - 1) - 1) continue;
      const { at, parts } = partsAt(count, (x - from) / step);
      if (push.above > 0) contact([[push.above - 1, -1]], at, parts, -push.top);
      if (push.above < lines.length) contact([[push.above, 1]], at, parts, push.bottom);
    }
  }
  if (!contacts.length) return;
  for (let i = 0; i + 1 < lines.length; i++) {
    for (let k = 1; k < count - 1; k++) contact([[i + 1, 1], [i, -1]], k, [1], gap);
  }
  /** 这一串数在这一处是多少 */
  const value = (line: ArrayLike<number>, at: number, parts: readonly number[]) => parts.reduce((sum, part, k) => sum + part * line[at + k]!, 0);
  const move = (one: Contact, force: number) =>
    one.on.forEach(([line, sign], q) => {
      for (let k = 0; k < count; k++) lines[line]![k]! += sign * force * one.moves[q]![k]!;
    });
  for (let turn = 0; turn < TURNS; turn++) {
    const rulers = lines.map((line) => ruler(line, step, flatStart));
    for (const one of contacts) {
      one.moves = one.on.map(([line]) => rulers[line]!(one.at, one.parts));
      one.own = one.moves.reduce((sum, moved) => sum + value(moved, one.at, one.parts), 0);
    }
    // 照新的软尺从原样重新推：上一遍使的劲原样加回来，省得从头磨
    lines.forEach((line, i) => line.forEach((_, k) => (line[k] = home[i]![k]!)));
    for (const one of contacts) if (one.force) move(one, one.force);
    for (let round = 0; round < ROUNDS; round++) {
      let most = 0;
      for (const one of contacts) {
        const has = one.on.reduce((sum, [line, sign]) => sum + sign * value(lines[line]!, one.at, one.parts), 0);
        const more = Math.max(-one.force, (one.least - has) / one.own);
        if (!more) continue;
        one.force += more;
        move(one, more);
        most = Math.max(most, Math.abs(more * one.own));
      }
      if (most < STILL) break;
    }
  }
}
