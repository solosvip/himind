// 换筛选（全部、未读、标星……）时，新的那份列表还在装、一条都还没到：接着摆上一份，到了再换（待定第 152 张）。
// 不然中间空一两帧：正看着的那条在空列表里找不到，详情当成关了，侧栏、列表那一栏跟着要变又变回来——列表左右跳一下。
// 只管同一页里换的；换到别的页照旧从空的开始。后台忙、新的那份迟迟不到，最多摆 HOLD_MS，再久照实摆「还在装」。
// 摆上一份时列表的 key（place）也是上一份的：列表不重新装、滚到哪还在哪，新的到了一起换。
// 换筛选以后开哪一条（useBrowse 的 refilter）照新的那份算，不照这里摆的。
import { useEffect, useRef, useState } from 'react';
import type { FeedState, ItemsFeed } from '../../item-list';

/** 新的那份最多等多久，再久照实摆「还在装」（后台平常几十毫秒就回话，等过一秒多半是在忙，别一直摆着旧的） */
export const HOLD_MS = 1000;

export interface Shown {
  feed: ItemsFeed;
  state: FeedState;
  /** 列表的 key：哪一页、哪个筛选 */
  place: string;
  page: string;
}

/** 这一帧摆哪一份：新的还在装、一条都还没有，又是同一页里换的，摆上一份；等过头了（expired）照实摆 */
export function steadyPick(last: Shown | null, next: Shown, expired: boolean): Shown {
  const waiting = next.state.status === 'loading' && next.state.items.length === 0;
  return waiting && !expired && last !== null && last.feed !== next.feed && last.page === next.page ? last : next;
}

export function useSteadyList(next: Shown): Shown {
  const last = useRef<Shown | null>(null);
  const [expired, setExpired] = useState<ItemsFeed | null>(null);
  const shown = steadyPick(last.current, next, expired === next.feed);
  const holding = shown !== next;
  useEffect(() => {
    if (!holding) return;
    const timer = setTimeout(() => setExpired(next.feed), HOLD_MS);
    return () => clearTimeout(timer);
  }, [holding, next.feed]);
  // 摆的是新的才记下：摆着上一份时它不动（停了的那份也不会再变）
  if (!holding) last.current = next;
  return shown;
}
