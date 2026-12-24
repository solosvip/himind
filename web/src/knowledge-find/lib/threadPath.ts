// 从树上一片叶子引到右边一个主题名前面的线（定稿 走向一.html）：横着缓缓过去，路上压到写着的名字，从它上头或底下绕开。只有计算。
import { clamp, mix, pointOn, POINTS } from '../../strands';

type Point = readonly [x: number, y: number];

/** 一个竖写的名字，连着它底下的叶子占着的那一块 */
export interface Bar {
  left: number;
  right: number;
  top: number;
  bottom: number;
}

/** 起头先往上拱多高 */
const LIFT = 26;
/** 离名字左右至少这么远；从上头、底下过时离它多远，几根一起绕时一根比一根多让多少 */
const ASIDE = 5;
const CLEAR = 9;
const STEP = 5;
/** 绕了还压着，再往外让多少；最多改这么多回 */
const MORE = 8;
const ROUNDS = 8;

const ease = (t: number) => t * t * (3 - 2 * t);

/** 没有名字挡着时怎么走：横着走到几成，高低走到哪 */
const free = ([x0, y0]: Point, [x1, y1]: Point) => (x: number) => {
  const t = clamp((x - x0) / (x1 - x0), 0, 1);
  return mix(y0, y1, ease(t)) - LIFT * Math.sin(Math.PI * Math.min(1, t * 1.6)) * (1 - t);
};

/** 依次经过这几点、中间不鼓包的一条曲线（单调三次插值）；点从左往右排 */
function through(points: readonly Point[]): (x: number) => number {
  const slope = points.slice(1).map(([x, y], i) => (y - points[i]![1]) / (x - points[i]![0]));
  const tilt = points.map((_, i) => {
    const [before, after] = [slope[i - 1], slope[i]];
    if (before === undefined || after === undefined) return (before ?? after)! * 0.4;
    return before * after <= 0 ? 0 : (2 * before * after) / (before + after);
  });
  return (x) => {
    const next = points.findIndex((point) => point[0] >= x);
    const i = clamp((next < 0 ? points.length : next) - 1, 0, points.length - 2);
    const [[xa, ya], [xb, yb]] = [points[i]!, points[i + 1]!];
    const t = clamp((x - xa) / (xb - xa), 0, 1);
    const bow = t * (1 - t) * (1 - t) * tilt[i]! - t * t * (1 - t) * tilt[i + 1]!;
    return mix(ya, yb, ease(t)) + (xb - xa) * bow;
  };
}

/** 画出来的那条线压没压着它 */
function covers(path: readonly number[], { left, right, top, bottom }: Bar): boolean {
  const step = (path.at(-2)! - path[0]!) / (POINTS - 1);
  const [from, to] = [left - ASIDE, right + ASIDE].map((x) => (x - path[0]!) / step) as [number, number];
  for (let i = Math.max(0, Math.floor(from) - 1); i <= Math.min(POINTS - 2, Math.ceil(to)); i++) {
    for (let q = 0; q <= 8; q++) {
      const [x, y] = pointOn(path, i, q / 8);
      if (x > left - ASIDE && x < right + ASIDE && y > top && y < bottom) return true;
    }
  }
  return false;
}

interface Way {
  cost: number;
  points: readonly Point[];
}

/** 几种走法里接到下一点起落最小的那一种：挨得近的两个名字不会一个从上头、一个从底下 */
function onward(ways: readonly Way[], next: Point): Way {
  const all = ways.map(({ cost, points }) => {
    const [x, y] = points.at(-1)!;
    return { cost: cost + (next[1] - y) ** 2 / Math.max(1, next[0] - x), points: [...points, next] };
  });
  return all.reduce((least, one) => (one.cost < least.cost ? one : least));
}

/** 一条线的骨架（POINTS 个点摊平）。bars 是写着的名字；k 是第几根，几根一起绕过同一个名字时错开 */
export function threadPath(from: Point, to: Point, bars: readonly Bar[], k = 0): number[] {
  const inWay = bars.filter((bar) => bar.left > from[0] && bar.right < to[0]).sort((a, b) => a.left + a.right - b.left - b.right);
  const draw = (at: (x: number) => number) =>
    Array.from({ length: POINTS }, (_, i): Point => {
      const x = mix(from[0], to[0], i / (POINTS - 1));
      return i === 0 ? from : i === POINTS - 1 ? to : [x, at(x)];
    }).flat();
  let path = draw(free(from, to));
  /** 要绕开的几个，各离开多远 */
  const round = new Map<Bar, number>();
  for (let n = 0; n < ROUNDS; n++) {
    const hit = inWay.filter((bar) => covers(path, bar));
    if (!hit.length) break;
    for (const bar of hit) round.set(bar, round.has(bar) ? round.get(bar)! + MORE : CLEAR + k * STEP);
    let ways: Way[] = [{ cost: 0, points: [from] }];
    for (const bar of inWay) {
      const off = round.get(bar);
      if (off === undefined) continue;
      // 名字顶到最上面的，上头没有地方，只能从底下走
      const heights = [bar.top - off, bar.bottom + off].filter((y) => y > 0);
      ways = heights.map((y) => onward(ways, [(bar.left + bar.right) / 2, y]));
    }
    path = draw(through(onward(ways, to).points));
  }
  return path;
}
