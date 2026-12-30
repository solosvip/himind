// 平常框停在这一栏底下正中。有的页有自己的讲究：知识树的根从它两边淌下去，主题页、原文页它对着正文，分支页让开右边一行行的字，
// 主题页底下另有一条时它收成那一条右边的一颗圆。那几页用 useBarSeat 说一声停在哪，走了就还原。
// 页面在同一个地方要写自己的东西时，用 useBarYield 请它先让开（按 ⌘F 照样出来）。
// 换页时旧的一页先走、新的一页晚一点才画好：等一小会儿再还原，不先挪到正中又挪回去。
import { useLayoutEffect, useSyncExternalStore } from 'react';
import { createStore } from '../../parts';
import { bar } from './bar';
import { moved } from './moved';

export interface Seat {
  /** 对着哪条竖线，从这一栏左边量起 */
  x: number;
  /** 离这一栏底边多远；不写照平常的 */
  bottom?: number;
  /** 收着时最宽多少 */
  width?: number;
  /** 收着时只是一颗圆，点开以后对着这条竖线 */
  round?: number;
}

const GRACE = 160;
export const seats = createStore<Seat | null>(null);
export const yielding = createStore(false);
let going = 0;

/** 这一页的框停在哪；null 是照平常的。回的 on 是它开着、展开着没有，away 是用户把它拖到别处去了 */
export function useBarSeat(seat: Seat | null): { on: boolean; away: boolean } {
  const { x, bottom, width, round } = seat ?? { x: null };
  useLayoutEffect(() => {
    if (x === null) return;
    clearTimeout(going);
    const mine: Seat = { x, bottom, width, round };
    seats.set(mine);
    return () => {
      going = window.setTimeout(() => seats.get() === mine && seats.set(null), GRACE);
    };
  }, [x, bottom, width, round]);
  const on = useSyncExternalStore(bar.subscribe, () => bar.get().on || bar.get().talk);
  const away = useSyncExternalStore(moved.subscribe, () => moved.get() !== null);
  return { on, away };
}

/** 收着的时候先让开 */
export function useBarYield(off: boolean): void {
  useLayoutEffect(() => {
    if (!off) return;
    yielding.set(true);
    return () => yielding.set(false);
  }, [off]);
}
