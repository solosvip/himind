// 时间轴旁的浮条、滚动时浮出的日期怎么写（照新原型 基础.js 的 dayLabel、monthLabel）：
// 天写「今天」「昨天」，更早的写日期（照 shared 的 dateText：今年不写年份），浮条上再加星期几；月、年一律带年份。
import { dateText } from '../../shared';
import type { Segment } from './segments';

const WEEK = '日一二三四五六';

const sameDay = (a: Date, b: Date) => a.getFullYear() === b.getFullYear() && a.getMonth() === b.getMonth() && a.getDate() === b.getDate();
const yesterday = (now: Date) => new Date(now.getFullYear(), now.getMonth(), now.getDate() - 1);

function dayText(at: Date, now: Date, week: boolean): string {
  if (sameDay(at, now)) return '今天';
  if (sameDay(at, yesterday(now))) return '昨天';
  return week ? `${dateText(at, now)} 周${WEEK[at.getDay()]}` : dateText(at, now);
}

export function segmentText(segment: Segment, now: Date): string {
  const at = segment.from;
  if (segment.kind === 'day') return dayText(at, now, true);
  if (segment.kind === 'month') return `${at.getFullYear()}年${at.getMonth() + 1}月`;
  return `${at.getFullYear()}年`;
}

/** 眼前那条是哪天存的 */
export const chipText = (savedAt: Date, now: Date) => dayText(savedAt, now, false);
