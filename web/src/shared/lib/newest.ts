// 同一样东西隔一会儿问一次后台：哪一回的回话算数、现在该不该再问。设置里的各页、收件箱共用。
//
// 只认最近问的那一回不行：后台回得比问的间隔还慢时，每一回还没回来就被下一回作废，页面一直停在旧的（待定第 220 张）。
// 所以照先后认：比画着的新就算数，晚回来的旧回话才不要；自己改过以后，改之前问的都不算。
// 上一回还没回来就先不问，免得越堆越多；过了 LOST_MS 还没回，当它丢了，照样再问。

/** 多久（毫秒）没回就当丢了 */
const LOST_MS = 10_000;

export interface Newest {
  /** 问出去了：给这一回一个号，回来时拿它问算不算数 */
  ask(): number;
  /** 这一回回来了，算不算数。没要到的（ok 是 false）只认最近一回：后面还有在路上的，等它 */
  take(mine: number, ok: boolean): boolean;
  /** 别处拿到了更新的样子（改完后台回的）：之前问的都不算了 */
  skip(): void;
  /** 上一回还没回来，隔一会儿一次的这回先别问 */
  waiting(): boolean;
}

export function newest(): Newest {
  let asked = 0;
  /** 画着的是第几回的 */
  let shown = 0;
  /** 最近一回什么时候问的；回来了是 null */
  let since: number | null = null;
  return {
    ask() {
      since = performance.now();
      return ++asked;
    },
    take(mine, ok) {
      const last = mine === asked;
      if (last) since = null;
      if (mine <= shown || (!ok && !last)) return false;
      shown = mine;
      return true;
    },
    skip() {
      shown = asked;
      since = null;
    },
    waiting: () => since !== null && performance.now() - since < LOST_MS,
  };
}
