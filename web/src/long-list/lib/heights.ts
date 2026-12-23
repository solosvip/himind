// 长列表每一行多高（照 新原型/虚拟列表.js）：量过的用真实值；没量过的先估，估一次记住，宽度变了才重估。
// 几千行时每量到一行就把全部重估一遍，新原型里曾让第一次滚到的地方每帧多花 40 毫秒，所以估过的都记着。
// 每行顶上离列表开头多远（offset）是一路加起来的，算一次留着，哪一行高度变了才重算。
// 只有算数，不碰页面，好单独测。

export type RowKey = string | number;

export interface Heights<R> {
  /** 换一批行：不在这批里的行，量过的、估过的都丢掉（分段装的时候内存不跟着涨） */
  setRows(rows: readonly R[]): void;
  /** 宽度变了：估的全部按新宽度重估；量过的只留 keep 里的（画着的那几行，马上会重量），别的文字会重新折行，丢掉重估 */
  setWidth(width: number, keep: ReadonlySet<RowKey>): void;
  /** 量到一行的真实高度；和记着的不一样时回 true */
  measure(key: RowKey, height: number): boolean;
  /** 第 i 行顶上离列表开头多远；offset(行数) 是所有行加起来的高 */
  offset(i: number): number;
  /** 离列表开头 y 的地方落在第几行（在第一行上面算第一行，在最后一行下面算最后一行；一行都没有是 0） */
  indexAt(y: number): number;
  readonly count: number;
}

export function createHeights<R>(keyOf: (row: R) => RowKey, estimate: (row: R, width: number) => number): Heights<R> {
  let rows: readonly R[] = [];
  let width = 0;
  const measured = new Map<RowKey, number>();
  const estimated = new Map<RowKey, number>();
  let offsets: Float64Array | null = null;

  function height(row: R): number {
    const key = keyOf(row);
    const real = measured.get(key);
    if (real !== undefined) return real;
    let guess = estimated.get(key);
    if (guess === undefined) {
      guess = estimate(row, width);
      estimated.set(key, guess);
    }
    return guess;
  }

  function table(): Float64Array {
    if (offsets) return offsets;
    const next = new Float64Array(rows.length + 1);
    for (let i = 0; i < rows.length; i++) next[i + 1] = next[i]! + height(rows[i]!);
    offsets = next;
    return next;
  }

  const forgetExcept = (map: Map<RowKey, number>, keep: ReadonlySet<RowKey>) => {
    for (const key of map.keys()) if (!keep.has(key)) map.delete(key);
  };

  return {
    setRows(next) {
      rows = next;
      const keys = new Set(next.map(keyOf));
      forgetExcept(measured, keys);
      forgetExcept(estimated, keys);
      offsets = null;
    },
    setWidth(next, keep) {
      if (next === width) return;
      width = next;
      estimated.clear();
      forgetExcept(measured, keep);
      offsets = null;
    },
    measure(key, real) {
      if (measured.get(key) === real) return false;
      measured.set(key, real);
      offsets = null;
      return true;
    },
    offset(i) {
      const all = table();
      return all[Math.max(0, Math.min(i, rows.length))]!;
    },
    indexAt(y) {
      const all = table();
      let low = 0;
      let high = rows.length - 1;
      while (low < high) {
        const mid = (low + high + 1) >> 1;
        if (all[mid]! <= y) low = mid;
        else high = mid - 1;
      }
      return Math.max(0, low);
    },
    get count() {
      return rows.length;
    },
  };
}
