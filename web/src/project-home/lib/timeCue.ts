// 从一句话里认出「大概什么时候」：上个月、去年冬天、最近三个月、2024 年 12 月（GitHub这条线第 11 张，照搬 HiGitHub 的 timecue）。
// 认出来的那几个字从要搜的词里拿掉，变成一个时间范围；一句话里只认一处。纯计算，today 由外面给。

export interface TimeRange {
  from: Date;
  to: Date;
}

export interface TimeCue extends TimeRange {
  /** 给人看的：「2026 年 11 月」「8 月 1 日 – 9 月 3 日」 */
  label: string;
  /** 原话里那几个字；在时间轴上拖出来的是空的 */
  said: string;
}

const DAY = 86_400_000;
const NUM: Record<string, number> = {
  一: 1, 二: 2, 两: 2, 三: 3, 四: 4, 五: 5, 六: 6, 七: 7, 八: 8, 九: 9, 十: 10, 十一: 11, 十二: 12, 半: 0.5, 几: 3,
};
const N = '(\\d+|十[一二]?|[一二两三四五六七八九半几])';
const num = (raw = '') => NUM[raw] ?? Number(raw);

const startOfDay = (date: Date) => new Date(date.getFullYear(), date.getMonth(), date.getDate());
const endOfDay = (date: Date) => new Date(date.getFullYear(), date.getMonth(), date.getDate(), 23, 59, 59, 999);
/** 从哪年第几个月头一天，到哪年第几个月最后一天 */
const months = (fromYear: number, fromMonth: number, toYear: number, toMonth: number): TimeRange => ({
  from: new Date(fromYear, fromMonth, 1),
  to: endOfDay(new Date(toYear, toMonth + 1, 0)),
});
const month = (year: number, at: number) => months(year, at, year, at);
const back = (today: Date, days: number) => new Date(today.getTime() - days * DAY);
const span = (today: Date, most: number, least: number): TimeRange => ({ from: startOfDay(back(today, most)), to: endOfDay(back(today, least)) });

const yearOf = (word: string | undefined, today: Date) => today.getFullYear() - (word === '去年' ? 1 : word === '前年' ? 2 : 0);
const SEASON: Record<string, number> = { 春: 2, 夏: 5, 秋: 8, 冬: 11 };
const season = (year: number, word = '春') => months(year, SEASON[word] ?? 2, year, (SEASON[word] ?? 2) + 2);

function week(today: Date, offset: number): TimeRange {
  // 周一是一周的开始
  const monday = startOfDay(back(today, ((today.getDay() + 6) % 7) - offset * 7));
  return { from: monday, to: endOfDay(new Date(monday.getFullYear(), monday.getMonth(), monday.getDate() + 6)) };
}

const unitDays = (unit = '') => (unit.includes('天') ? 1 : /周|星期/.test(unit) ? 7 : unit.includes('月') ? 30.4 : 365);

/** 「三个月前」：以那一天为中心，前后各放宽三分之一 */
function around(today: Date, days: number): TimeRange {
  const slack = Math.max(4, days / 3);
  return span(today, days + slack, Math.max(0, days - slack));
}

/** 只说「11 月」：最近的、不在以后的那个 11 月 */
function recentMonth(today: Date, at: number): TimeRange | null {
  if (!Number.isInteger(at) || at < 0 || at > 11) return null;
  return month(at <= today.getMonth() ? today.getFullYear() : today.getFullYear() - 1, at);
}

function recentSeason(today: Date, word: string | undefined): TimeRange {
  const now = season(today.getFullYear(), word);
  return now.from > today ? season(today.getFullYear() - 1, word) : now;
}

/** 每条：怎么认、怎么算出范围。排在前面的先认 */
const RULES: readonly (readonly [RegExp, (m: RegExpExecArray, today: Date) => TimeRange | null])[] = [
  [/(\d{4})\s*年\s*(\d{1,2})\s*月份?/, (m) => month(Number(m[1]), Number(m[2]) - 1)],
  [new RegExp(`(今年|去年|前年)\\s*${N}\\s*月份?`), (m, today) => month(yearOf(m[1], today), num(m[2]) - 1)],
  [/(今年|去年|前年)\s*([春夏秋冬])[天季]/, (m, today) => season(yearOf(m[1], today), m[2])],
  [/(今年|去年|前年)\s*上半年/, (m, today) => months(yearOf(m[1], today), 0, yearOf(m[1], today), 5)],
  [/(今年|去年|前年)\s*下半年/, (m, today) => months(yearOf(m[1], today), 6, yearOf(m[1], today), 11)],
  [/(今年|去年|前年)\s*年初/, (m, today) => months(yearOf(m[1], today), 0, yearOf(m[1], today), 2)],
  [/(今年|去年|前年)\s*年底/, (m, today) => months(yearOf(m[1], today), 9, yearOf(m[1], today), 11)],
  [/(\d{4})\s*年/, (m) => months(Number(m[1]), 0, Number(m[1]), 11)],
  [/今年|去年|前年/, (m, today) => months(yearOf(m[0], today), 0, yearOf(m[0], today), 11)],
  [/上上个?月/, (_, today) => month(today.getFullYear(), today.getMonth() - 2)],
  [/上个?月/, (_, today) => month(today.getFullYear(), today.getMonth() - 1)],
  [/这个?月|本月/, (_, today) => month(today.getFullYear(), today.getMonth())],
  [/上上(周|星期|礼拜)/, (_, today) => week(today, -2)],
  [/上(周|个?星期|个?礼拜)/, (_, today) => week(today, -1)],
  [/(这|本)(周|个?星期|个?礼拜)/, (_, today) => week(today, 0)],
  [/今天/, (_, today) => span(today, 0, 0)],
  [/昨天/, (_, today) => span(today, 1, 1)],
  [/前天/, (_, today) => span(today, 2, 2)],
  [new RegExp(`(?:最近|近|过去|这)\\s*${N}\\s*(天|周|个?星期|个?月|年)`), (m, today) => span(today, Math.round(num(m[1]) * unitDays(m[2])), 0)],
  [new RegExp(`${N}\\s*(天|周|个?星期|个?月|年)\\s*(?:之前|以前|前)`), (m, today) => around(today, num(m[1]) * unitDays(m[2]))],
  [/前几天|这几天|最近几天|这两天|前两天/, (_, today) => span(today, 7, 0)],
  [/前段时间|前阵子|前一阵子?/, (_, today) => span(today, 120, 14)],
  [/很久以前|很早以前|好久以前|最早/, (_, today) => ({ from: new Date(2008, 0, 1), to: endOfDay(back(today, 540)) })],
  [/最近|近期|近来|不久前|刚刚|刚才/, (_, today) => span(today, 30, 0)],
  [new RegExp(`${N}\\s*月份?`), (m, today) => recentMonth(today, num(m[1]) - 1)],
  [/([春夏秋冬])[天季]/, (m, today) => recentSeason(today, m[1])],
];

const pad = (n: number) => String(n).padStart(2, '0');

/** 一段时间怎么写给人看 */
export function rangeLabel({ from, to }: TimeRange): string {
  const [fromYear, toYear] = [from.getFullYear(), to.getFullYear()];
  const [fromMonth, toMonth] = [from.getMonth() + 1, to.getMonth() + 1];
  const whole = from.getDate() === 1 && to.getDate() === new Date(toYear, toMonth, 0).getDate();
  if (whole && fromYear === toYear) {
    if (fromMonth === toMonth) return `${fromYear} 年 ${fromMonth} 月`;
    return fromMonth === 1 && toMonth === 12 ? `${fromYear} 年` : `${fromYear} 年 ${fromMonth} – ${toMonth} 月`;
  }
  if (whole) return `${fromYear}.${pad(fromMonth)} – ${toYear}.${pad(toMonth)}`;
  const day = (date: Date) => `${date.getMonth() + 1} 月 ${date.getDate()} 日`;
  return from.toDateString() === to.toDateString() ? day(from) : `${day(from)} – ${day(to)}`;
}

/** 第几个月：年 × 12 + 月，时间轴一根柱子一个 */
export const monthKey = (date: Date) => date.getFullYear() * 12 + date.getMonth();
export const monthOf = (key: number) => new Date(Math.floor(key / 12), key % 12, 1);

/** 时间轴上拖出来的：从第几个月到第几个月 */
export function monthsCue(a: number, b: number): TimeCue {
  const [low, high] = [monthOf(Math.min(a, b)), monthOf(Math.max(a, b))];
  const range = months(low.getFullYear(), low.getMonth(), high.getFullYear(), high.getMonth());
  return { ...range, label: rangeLabel(range), said: '' };
}

/** 认出来的时间，和拿掉那几个字以后剩下的话；没说时间的 cue 是 null */
export function parseTimeCue(text: string, today: Date): { cue: TimeCue | null; rest: string } {
  for (const [pattern, toRange] of RULES) {
    const match = pattern.exec(text);
    const range = match && toRange(match, today);
    if (!match || !range || Number.isNaN(range.from.getTime())) continue;
    const to = range.to > endOfDay(today) ? endOfDay(today) : range.to;
    if (range.from > to) continue;
    const rest = `${text.slice(0, match.index)} ${text.slice(match.index + match[0].length)}`.replace(/\s+/g, ' ').trim();
    const found = { from: range.from, to };
    return { cue: { ...found, label: rangeLabel(found), said: match[0].trim() }, rest };
  }
  return { cue: null, rest: text };
}
