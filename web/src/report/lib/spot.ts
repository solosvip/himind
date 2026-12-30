// 正看着报告里的哪一处：点了小数字，那一颗亮着，右边打开那条、标黄那句；上一处、下一处在同一条收藏被引的几句之间换。
// 换了别的收藏、关上了就不算；从右边那一列点开的没有哪一处。
import { useSyncExternalStore } from 'react';
import { createStore } from '../../parts';
import type { ReportFeed } from './reportFeed';
import { spotsOf, type Spot } from './readReport';

interface Held {
  report: number;
  /** 正文里从头数第几处 */
  at: number;
  /** 打开的是哪条收藏 */
  item: number;
}

export const held = createStore<Held | null>(null);
export const hold = (next: Held | null) => held.set(next);

export interface SpotSeat {
  /** 「2 / 5」 */
  text: string;
  step(dir: 'prev' | 'next'): void;
}

/** 详情开着的是从哪一处点过来的：第几处、换上一处下一处；不是点小数字开的、只有一处的是 null */
export function useSpot(feed: ReportFeed | null, opened: number | null, show: (spot: Spot) => void): SpotSeat | null {
  const now = useSyncExternalStore(held.subscribe, held.get), report = feed?.report();
  if (!feed || !report || !now || now.report !== feed.id || now.item !== opened) return null;
  const all = spotsOf(report), its = all.flatMap((one, at) => (one.source.id === opened && one.source.item ? [at] : [])), here = its.indexOf(now.at);
  if (here < 0 || its.length < 2) return null;
  return {
    text: `${here + 1} / ${its.length}`,
    step(dir) {
      const at = its[(here + (dir === 'next' ? 1 : -1) + its.length) % its.length]!;
      hold({ ...now, at });
      show(all[at]!);
    },
  };
}
