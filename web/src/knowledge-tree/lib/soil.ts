// 土里的点：一组是一段日子（一周、一个月……）里拆过的收藏，一个点长一根线；空心的是还没上树的。
// 中间留给底下的框，几组点排在它两边：老的在左，新的在右。地方窄了，一个点就再多代表几条。
import { mix } from '../../strands';
import type { River } from '../../bridge';
import { linesFor } from './plan';

export interface SoilDot {
  key: string;
  heap: number;
  x: number;
  y: number;
  /** 上了树的；没上的画成空心 */
  used: boolean;
  fresh: boolean;
  side: -1 | 1;
}

/** 一组点 */
export interface Tuft {
  heap: number;
  start: string;
  x: number;
  /** 最下面一排的底 */
  bottom: number;
  wide: number;
  fresh: boolean;
}

export interface Soil {
  top: number;
  /** 点和点隔多远 */
  pitch: number;
  dots: SoilDot[];
  tufts: Tuft[];
}

export interface SoilInput {
  heaps: River['heaps'];
  /** 每组长出几根线、其中几根是最近更新的 */
  grown: readonly { lines: number; fresh: number }[];
  /** 一根线代表几条收藏 */
  per: number;
  center: number;
  /** 离正中多近、多远之间放点 */
  near: number;
  far: number;
  top: number;
  /** 最多几排 */
  rows: number;
}

const PITCH = 5;
/** 两组点之间至少空这么多 */
const APART = 9;

/** n 个点排成几列 */
const columnsOf = (n: number, rows: number) => Math.max(n > 44 ? 7 : n > 28 ? 6 : n > 12 ? 5 : 4, Math.ceil(n / rows));

export function soilOf({ heaps, grown, per, center, near, far, top, rows }: SoilInput): Soil {
  // 实心的照长出几根线来画，空心的照比例
  const sizes = heaps.map(({ items, loose }, i) => {
    const used = Math.max(0, items - loose);
    const { lines, fresh } = grown[i] ?? { lines: 0, fresh: 0 };
    const solid = per === 1 ? used : Math.min(used, Math.max(1, lines));
    const green = Math.min(solid, per === 1 ? fresh : Math.min(fresh, solid));
    return { old: solid - green, green, loose: linesFor(loose, per) };
  });
  const half = Math.ceil(heaps.length / 2);
  const room = far - near + 38;
  const shrunk = (n: number, share: number) => Math.ceil(n / share);
  const countOf = (i: number, share: number) => shrunk(sizes[i]!.old, share) + shrunk(sizes[i]!.green, share) + shrunk(sizes[i]!.loose, share);
  const wideOf = (i: number, share: number) => Math.min(countOf(i, share), columnsOf(countOf(i, share), rows)) * PITCH;
  const fits = (share: number) =>
    [[0, half], [half, heaps.length]].every(([from, to]) => {
      let sum = (to! - from! - 1) * APART;
      for (let i = from!; i < to!; i++) sum += wideOf(i, share);
      return sum <= room;
    });
  let share = 1;
  while (share < 30 && !fits(share)) share += 1;

  const tufts = heaps.map(({ start }, heap): Tuft & { columns: number; count: number } => {
    const count = countOf(heap, share);
    const columns = Math.max(1, columnsOf(count, rows));
    const bottom = top + Math.ceil(count / columns) * PITCH;
    return { heap, start, x: center, bottom, wide: Math.min(count, columns) * PITCH, fresh: sizes[heap]!.green > 0, columns, count };
  });
  spread(tufts.slice(0, half), -1, center, near, far);
  spread(tufts.slice(half), 1, center, near, far);

  const dots = tufts.flatMap(({ heap, x, columns, count }): SoilDot[] => {
    const { old, green, loose } = sizes[heap]!;
    const [plain, bright, hollow] = [shrunk(old, share), shrunk(green, share), shrunk(loose, share)];
    const side = heap < half ? -1 : 1;
    // 最近更新的放在最上面一排、靠外那头
    const at = side < 0 ? 0 : Math.max(0, Math.min(plain, columns - bright));
    return Array.from({ length: count }, (_, i) => {
      const fresh = i >= at && i < at + bright;
      const row = Math.floor(i / columns);
      const inRow = Math.min(columns, count - row * columns);
      return { key: `dot:${heap}/${i}`, heap, x: x + ((i % columns) - (inRow - 1) / 2) * PITCH, y: top + row * PITCH, used: i < count - hollow, fresh, side };
    });
  });
  return { top, pitch: PITCH, dots, tufts: tufts.map(({ columns: _c, count: _n, ...tuft }) => tuft) };
}

/** 一边的几组匀着排；挨得太近就照各组多宽重新分 */
function spread(tufts: Tuft[], side: -1 | 1, center: number, near: number, far: number): void {
  const last = tufts.length - 1;
  const lone = side < 0 ? 0.4 : 0.6;
  tufts.forEach((tuft, i) => {
    const at = last < 1 ? lone : i / last;
    tuft.x = side < 0 ? center - mix(far, near, at) : center + mix(near, far, at);
  });
  if (tufts.every((tuft, i) => !i || tuft.x - tufts[i - 1]!.x > (tuft.wide + tufts[i - 1]!.wide) / 2 + 7)) return;
  const [from, to] = [near - 22, far + 16];
  const gap = (to - from - tufts.reduce((sum, tuft) => sum + tuft.wide, 0)) / Math.max(1, last);
  let at = side < 0 ? center - to : center + from;
  for (const tuft of tufts) {
    tuft.x = at + tuft.wide / 2;
    at += tuft.wide + gap;
  }
}
