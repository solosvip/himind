// 一条线路上碰到的每个名字，从它上头过还是底下过：和本来的走势差得最少、起落最缓的一路。只有计算。

/** 一个竖写的名字，连着它底下的叶子占着的那一块 */
export interface Bar {
  left: number;
  right: number;
  top: number;
  bottom: number;
}

/** 从一个名字的上头（-1）还是底下（1）过 */
export type Side = -1 | 1;

/** 走到这儿花了多少、离本来的走势差多少、实际多高、上一段大的起落是往哪走 */
interface Way {
  cost: number;
  x: number;
  off: number;
  y: number;
  dy: number;
  sides: readonly Side[];
}

/** 离名字左右至少这么远 */
export const ASIDE = 5;
/** 实际上下走了多远也算钱，算几倍（光看离本来走势差多少，会钻到一个名字底下、马上又翻到下一个上头） */
const RISE = 3;
/** 掉头另罚几倍：刚升就降、刚降就升，两段都超过 SWING 才算（防：线上鼓出一个尖钩） */
const BACK = 8;
const SWING = 20;
/** 本来就离它这么远的名字不算经过点：后面的起落还能从起头算起 */
const FAR = 40;

/** home 是没有名字时怎么走，bars（上下已经留了空）从左往右排。每到一个名字，本来的高度、各个名字的上沿下沿都试一遍，留下花得最少的 */
export function passSides(home: (x: number) => number, x0: number, x1: number, bars: readonly Bar[]): readonly Side[] {
  const levels = bars.flatMap((bar) => [bar.top, bar.bottom]);
  let ways: Way[] = [{ cost: 0, x: x0, off: 0, y: home(x0), dy: 0, sides: [] }];
  /** 走到 x 那儿、差 off、高 y，从哪一路接过来最省：短短一截里起落越大越费 */
  const reach = (x: number, off: number, y: number) => {
    let best = { cost: Infinity, was: ways[0]!, dy: 0 };
    for (const was of ways) {
      const rise = y - was.y;
      const big = Math.abs(rise) > SWING;
      const back = big && was.dy * rise < 0 ? Math.min(Math.abs(was.dy), Math.abs(rise)) : 0;
      const cost = was.cost + ((off - was.off) ** 2 + RISE * rise ** 2 + BACK * back ** 2) / Math.max(1, x - was.x);
      if (cost < best.cost) best = { cost, was, dy: big ? rise : was.dy };
    }
    return best;
  };
  for (const { left, right, top, bottom } of bars) {
    const [from, to] = [left - ASIDE, right + ASIDE];
    const [a, b, middle] = [home(from), home(to), home((from + to) / 2)];
    /** 高低在这一截里的走哪边；0 是压着它，或者上头已经没有地方 */
    const side = (high: number, low: number): Side | 0 => (high > 0 && low <= top ? -1 : high >= bottom ? 1 : 0);
    const heights = [{ off: 0, out: side(Math.min(a, b), Math.max(a, b)) }, ...levels.map((y) => ({ off: y - middle, out: side(y, y) }))];
    ways = heights.flatMap(({ off, out }) => {
      if (!out) return [];
      const { cost, was, dy } = reach(from, off, middle + off);
      const sides = [...was.sides, out];
      // 还没离开过本来的走势，这个名字又远远碰不着：不算经过点
      const spare = out < 0 ? top - Math.max(a, b) : Math.min(a, b) - bottom;
      if (off === 0 && was.x === x0 && spare >= FAR) return [{ ...was, cost, sides }];
      return [{ cost, x: to, off, y: middle + off, dy, sides }];
    });
  }
  return reach(x1, 0, home(x1)).was.sides;
}
