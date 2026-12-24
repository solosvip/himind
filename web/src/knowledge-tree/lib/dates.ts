// 土里每一组点底下写的日期。放不下就只写一部分：最老的和最新的一定写，中间的隔得开才写。
import type { River } from '../../bridge';
import { tuftOf } from './seat';
import type { Soil } from './soil';

type Say = (year: number, month: number, day: number) => string;

const monthDay: Say = (_, month, day) => `${month}.${day}`;
const fullDay: Say = (year, month, day) => `${year}.${month}.${day}`;

/** 一组怎么写、两个日期之间至少隔多远；exact 是最近更新里点中的那一天怎么写、它要多宽 */
const HEAPS: Record<River['grain'], { say: Say; room: number; exact: Say; wide: number }> = {
  week: { say: monthDay, room: 34, exact: monthDay, wide: 34 },
  month: { say: (_, month) => `${month} 月`, room: 34, exact: monthDay, wide: 34 },
  quarter: { say: (year, month) => `${year}.${month}–${month + 2}`, room: 66, exact: fullDay, wide: 66 },
  half: { say: (year, month) => `${year} ${month < 7 ? '上' : '下'}半年`, room: 72, exact: fullDay, wide: 72 },
  year: { say: (year) => `${year}`, room: 36, exact: fullDay, wide: 60 },
};

/** 日期离最低一排点多远 */
const BELOW = 12;

export interface DateLabel {
  heap: number;
  text: string;
  x: number;
  y: number;
  fresh: boolean;
  /** 最近更新里：点中那一条那一组是 true，别的是 false */
  lit?: boolean;
}

/** focus 是最近更新点中的那一回：它收进来那天那一组写准确的那一天（自己改的那种没有这一天） */
export function dateLabels(soil: Soil, grain: River['grain'], focus?: { day?: string | undefined }): DateLabel[] {
  const { say, room, exact, wide } = HEAPS[grain];
  const hit = focus?.day ? tuftOf(soil, focus.day) : undefined;
  const y = Math.max(...soil.tufts.map((tuft) => tuft.bottom)) + BELOW;
  const last = soil.tufts.length - 1;
  const ends = soil.tufts.filter((_, i) => i === 0 || i === last);
  const between = soil.tufts.filter((_, i) => i !== 0 && i !== last);
  const put: DateLabel[] = [];
  // 点中的那一组先占位置
  for (const tuft of [...(hit ? [hit] : []), ...ends, ...between]) {
    if (put.some((one) => one.heap === tuft.heap || Math.abs(one.x - tuft.x) < (one.lit ? Math.max(room, wide) : room))) continue;
    const lit = tuft === hit;
    const [year, month, day] = (lit ? focus!.day! : tuft.start).split('-').map(Number) as [number, number, number];
    const text = (lit ? exact : say)(year, month, day);
    put.push({ heap: tuft.heap, text, x: tuft.x, y, fresh: tuft.fresh, ...(focus ? { lit } : {}) });
  }
  return put.sort((a, b) => a.x - b.x);
}
