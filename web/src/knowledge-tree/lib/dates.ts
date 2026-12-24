// 土里每一组点底下写的日期。放不下就只写一部分：最老的和最新的一定写，中间的隔得开才写。
import type { River } from '../../bridge';
import type { Soil } from './soil';

/** 一组怎么写、两个日期之间至少隔多远 */
const HEAPS: Record<River['grain'], { say(year: number, month: number, day: number): string; room: number }> = {
  week: { say: (_, month, day) => `${month}.${day}`, room: 34 },
  month: { say: (_, month) => `${month} 月`, room: 34 },
  quarter: { say: (year, month) => `${year}.${month}–${month + 2}`, room: 66 },
  half: { say: (year, month) => `${year} ${month < 7 ? '上' : '下'}半年`, room: 72 },
  year: { say: (year) => `${year}`, room: 36 },
};

/** 日期离最低一排点多远 */
const BELOW = 12;

export interface DateLabel {
  heap: number;
  text: string;
  x: number;
  y: number;
  fresh: boolean;
}

export function dateLabels(soil: Soil, grain: River['grain']): DateLabel[] {
  const { say, room } = HEAPS[grain];
  const y = Math.max(...soil.tufts.map((tuft) => tuft.bottom)) + BELOW;
  const last = soil.tufts.length - 1;
  const ends = soil.tufts.filter((_, i) => i === 0 || i === last);
  const between = soil.tufts.filter((_, i) => i !== 0 && i !== last);
  const put: DateLabel[] = [];
  for (const tuft of [...ends, ...between]) {
    if (put.some((one) => Math.abs(one.x - tuft.x) < room)) continue;
    const [year, month, day] = tuft.start.split('-').map(Number) as [number, number, number];
    put.push({ heap: tuft.heap, text: say(year, month, day), x: tuft.x, y, fresh: tuft.fresh });
  }
  return put.sort((a, b) => a.x - b.x);
}
