// 一根线的骨架和它画出来的样子。骨架是 POINTS 个点摊平成的一串数 [x0, y0, x1, y1, …]，
// 画出来是从这些点附近顺过去的一条曲线（三次 B 样条），头尾两个点一定经过。
// 树和叶子上的线都是 POINTS 个点：同一根线才能从这一页的位置，一点一点走到那一页的位置（tween.ts）。
// 不跟着换页走的线（找到的那几根，knowledge-find）点数随它自己，画法一样。

/** 树和叶子上的一根线几个骨架点 */
export const POINTS = 18;

/** 骨架：一串点摊平，长度是点数 * 2 */
export type Path = ArrayLike<number>;

/** POINTS 个点的线画出来是几段（点数加一）；一段六个数，照 bezierCurveTo 的顺序 */
export const SEGMENTS = POINTS + 1;

export const mix = (a: number, b: number, t: number) => a + (b - a) * t;
export const clamp = (value: number, low: number, high: number) => Math.max(low, Math.min(high, value));

let spare = new Float64Array(SEGMENTS * 6);
/** 够长的公用那一份 */
const room = (length: number) => (spare.length >= length ? spare : (spare = new Float64Array(length)));

/** 骨架变成贝塞尔（点数加一那么多段），写进 out（不给就写进公用的那一份，下一次调用会盖掉） */
export function bend(path: Path, out: Float64Array = room((path.length / 2 + 1) * 6)): Float64Array {
  const count = path.length / 2;
  let bx = path[0]!;
  let by = path[1]!;
  let cx = bx;
  let cy = by;
  for (let i = 1, o = 0; i <= count + 1; i++, o += 6) {
    const at = Math.min(i, count - 1) * 2;
    const ex = path[at]!;
    const ey = path[at + 1]!;
    out[o] = (2 * bx + cx) / 3;
    out[o + 1] = (2 * by + cy) / 3;
    out[o + 2] = (bx + 2 * cx) / 3;
    out[o + 3] = (by + 2 * cy) / 3;
    out[o + 4] = (bx + 4 * cx + ex) / 6;
    out[o + 5] = (by + 4 * cy + ey) / 6;
    bx = cx;
    by = cy;
    cx = ex;
    cy = ey;
  }
  return out;
}

/** 这条线在第 i 个骨架点附近（i 到 i+1 之间，t 从 0 到 1）真正经过的点：摆字的时候量线有没有从字上穿过去 */
export function pointOn(path: Path, i: number, t: number): [number, number] {
  const u = 1 - t;
  const weights = [(u * u * u) / 6, (3 * t * t * t - 6 * t * t + 4) / 6, (-3 * t * t * t + 3 * t * t + 3 * t + 1) / 6, (t * t * t) / 6];
  let x = 0;
  let y = 0;
  weights.forEach((weight, k) => {
    const at = clamp(i - 1 + k, 0, path.length / 2 - 1) * 2;
    x += weight * path[at]!;
    y += weight * path[at + 1]!;
  });
  return [x, y];
}

/** 能接着画线的地方：画布的 ctx、Path2D 都是 */
export type Pen = Pick<CanvasPath, 'moveTo' | 'bezierCurveTo'>;

/** 照骨架画这条线。part 是画到几成（0 到 1）：长出来的时候只画前面一截 */
export function trace(pen: Pen, path: Path, part = 1): void {
  const q = bend(path);
  const segments = path.length / 2 + 1;
  pen.moveTo(path[0]!, path[1]!);
  if (part >= 1) {
    for (let o = 0; o < segments * 6; o += 6) pen.bezierCurveTo(q[o]!, q[o + 1]!, q[o + 2]!, q[o + 3]!, q[o + 4]!, q[o + 5]!);
    return;
  }
  const stop = part * segments;
  let sx = path[0]!;
  let sy = path[1]!;
  for (let i = 0, o = 0; i < stop; i++, o += 6) {
    const [x1, y1, x2, y2, x, y] = [q[o]!, q[o + 1]!, q[o + 2]!, q[o + 3]!, q[o + 4]!, q[o + 5]!];
    const left = stop - i;
    if (left >= 1) {
      pen.bezierCurveTo(x1, y1, x2, y2, x, y);
      sx = x;
      sy = y;
      continue;
    }
    // 最后这一段只画前面 left 那么多（德卡斯特里奥切一刀）
    const ax = mix(sx, x1, left);
    const ay = mix(sy, y1, left);
    const mx = mix(x1, x2, left);
    const my = mix(y1, y2, left);
    const qx = mix(ax, mx, left);
    const qy = mix(ay, my, left);
    const wx = mix(mx, mix(x2, x, left), left);
    const wy = mix(my, mix(y2, y, left), left);
    pen.bezierCurveTo(ax, ay, qx, qy, mix(qx, wx, left), mix(qy, wy, left));
  }
}

/** 骨架整个挪一下 */
export function shifted(path: Path, dx: number, dy: number): Float64Array {
  const out = new Float64Array(path.length);
  for (let i = 0; i < out.length; i += 2) {
    out[i] = path[i]! + dx;
    out[i + 1] = path[i + 1]! + dy;
  }
  return out;
}
