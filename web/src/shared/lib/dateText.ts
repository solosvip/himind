// 日期全应用只有一种写法（照新原型 基础.js）：今年的写「10月17日」，往年的写「2025年10月17日」。
// 列表里一天以内的写「几分钟前」「几小时前」（agoText），详情里一律写日期（dateText）——列表看新旧、详情看哪天。
// 「现在」由调用方传进来，检查里好固定。几分钟前、几小时前一律往下取整（新原型是四舍五入，59 分半会写成「60分钟前」）。

const MINUTE = 60_000;

export function dateText(at: Date, now: Date): string {
  const year = at.getFullYear() === now.getFullYear() ? '' : `${at.getFullYear()}年`;
  return `${year}${at.getMonth() + 1}月${at.getDate()}日`;
}

const DAY = 1440 * MINUTE;
const dayStart = (at: Date) => new Date(at.getFullYear(), at.getMonth(), at.getDate()).getTime();
/** at 那天比 now 那天晚几天（昨天是 -1） */
export const daysFrom = (at: Date, now: Date): number => Math.round((dayStart(at) - dayStart(now)) / DAY);

/** 哪一天：「今天」「昨天」「11月15日」，不是今年的带年份 */
export const dayText = (at: Date, now: Date): string => ({ 0: '今天', [-1]: '昨天' })[daysFrom(at, now)] ?? dateText(at, now);

/** 几点几分：「9:05」 */
export const hourText = (at: Date): string => `${at.getHours()}:${String(at.getMinutes()).padStart(2, '0')}`;

/** 下回几点（下次备份、几点自动继续）：「15:00」「明天 3:00」「11月22日 3:00」 */
export function nextTimeText(at: Date, now: Date): string {
  const days = daysFrom(at, now);
  if (days === 0) return hourText(at);
  return `${days === 1 ? '明天' : dateText(at, now)} ${hourText(at)}`;
}

/** 只有日子的（2026-12-20）按本地那一天读：直接 new Date() 会按格林尼治零点算，西边的时区少写一天 */
export const dayDate = (on: string): Date => new Date(`${on}T00:00`);

/** 悬停在日期上看的：哪年哪月哪日几点几分（照新原型 基础.js 的 fullTime，年份总写） */
export function fullTimeText(at: Date): string {
  const two = (n: number) => String(n).padStart(2, '0');
  return `${at.getFullYear()}年${at.getMonth() + 1}月${at.getDate()}日 ${two(at.getHours())}:${two(at.getMinutes())}`;
}

export function agoText(at: Date, now: Date): string {
  const minutes = (now.getTime() - at.getTime()) / MINUTE;
  if (minutes < 1) return '刚刚';
  if (minutes < 60) return `${Math.floor(minutes)}分钟前`;
  if (minutes < 24 * 60) return `${Math.floor(minutes / 60)}小时前`;
  return dateText(at, now);
}
