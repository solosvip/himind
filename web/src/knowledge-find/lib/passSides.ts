// 一条线路上碰到的每个名字，从它上头过还是底下过：和本来的走势差得最少、起落最缓的一路。只有计算。

/** 一个竖写的名字，连着它底下的叶子占着的那一块 */
export interface Bar {
  left: number;
  right: number;
  top: number;
  bottom: number;
}

/** 每个名字的上头、底下已经贴着走了几根（离得不够近的算不到一根） */
export type Passed = Map<Bar, readonly [above: number, below: number]>;

/** 从一个名字的上头（-1）还是底下（1）过，至少让到哪 */
export interface Pass {
  bar: Bar;
  out: -1 | 1;
  edge: number;
}

/** 走到这儿花了多少、离本来的走势差多少 */
interface Way {
  cost: number;
  x: number;
  off: number;
  passes: readonly Pass[];
}

/** 离名字左右至少这么远 */
export const ASIDE = 5;
/** 从上头、底下过时离它多远；几根一起时一根比一根多让多少 */
const CLEAR = 9;
const STEP = 5;

/** home 是没有名字时怎么走，bars 从左往右排。每到一个名字，本来的高度、各个名字的上沿下沿都试一遍，留下花得最少的 */
export function passSides(home: (x: number) => number, x0: number, x1: number, bars: readonly Bar[], passed: Passed): readonly Pass[] {
  const edges = bars.map((bar) => {
    const [above, below] = passed.get(bar) ?? [0, 0];
    return [bar.top - CLEAR - above * STEP, bar.bottom + CLEAR + below * STEP] as const;
  });
  const levels = edges.flat();
  let ways: Way[] = [{ cost: 0, x: x0, off: 0, passes: [] }];
  /** 走到 x 那儿、差 off，从哪一路接过来最省：短短一截里起落越大越费 */
  const reach = (x: number, off: number) => {
    let best = { cost: Infinity, passes: ways[0]!.passes };
    for (const way of ways) {
      const cost = way.cost + (off - way.off) ** 2 / Math.max(1, x - way.x);
      if (cost < best.cost) best = { cost, passes: way.passes };
    }
    return best;
  };
  bars.forEach((bar, i) => {
    const [top, bottom] = edges[i]!;
    const [left, right] = [bar.left - ASIDE, bar.right + ASIDE];
    const [a, b, middle] = [home(left), home(right), home((left + right) / 2)];
    /** 高低在这一截里的走哪边；0 是压着它，或者上头已经没有地方 */
    const side = (high: number, low: number) => (high > 0 && low <= top ? -1 : high >= bottom ? 1 : 0);
    const heights = [{ off: 0, out: side(Math.min(a, b), Math.max(a, b)) } as const, ...levels.map((y) => ({ off: y - middle, out: side(y, y) }) as const)];
    ways = heights.flatMap(({ off, out }) => {
      if (out === 0) return [];
      const { cost, passes } = reach(left, off);
      return [{ cost, x: right, off, passes: [...passes, { bar, out, edge: out < 0 ? top : bottom }] }];
    });
  });
  return reach(x1, 0).passes;
}
