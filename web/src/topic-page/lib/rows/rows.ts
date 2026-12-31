// 照表排的一页：一节里一行一件事，一行就是一条说法。左边小名字，右边短句，后面跟着条件、谁说的、哪天；换过的留着原来那句。
// 这里只管哪几句排成一行、行后面写什么字；画在 RowList.tsx。
import type { Claim, Moment, Past, Topic } from '../../../bridge';
import { dateText, dayDate } from '../../../shared';
import { runs, withDates, type Line } from '../prose';

/** 一行一条说法 */
export interface Row {
  claim: string;
  /** 左边的小名字；还没起名的是空的，整行都写那句话 */
  name: string;
  line: Line;
}

export interface Rows {
  kind: 'rows';
  rows: readonly Row[];
}

/** 一节里有这么多句以上，又没写「结论」的，各节先收着 */
export const MANY = 40;

/** 页上写的那一句：有短句写短句，没有写整句 */
export const saidOf = ({ short, text }: Pick<Claim, 'short' | 'text'>): string => short || text;

/** 说法的字里自己带着 [^…] 的（抄来的脚注）不当记号认 */
const rowOf = (claim: Claim, now: Date | undefined): Row => {
  const said = saidOf(claim).replace(/\[\^[^\]\s]+\]/g, '');
  return { claim: claim.id, name: claim.label ?? '', line: runs(`${now ? withDates(said, now) : said}[^${claim.id}]`) };
};

export const rowsOf = (claims: readonly Claim[], now?: Date): Rows => ({ kind: 'rows', rows: claims.map((claim) => rowOf(claim, now)) });

/** 一节里几句合成的那一段叫什么（data-spot 开头那一截） */
export const rowsId = (facet: string) => `r-${facet}`;

/** 日子照知道多少写：2026-08-15 是「8月15日」，2026-08 是「8月」，2026 是「2026年」；不是今年的带上年份 */
export function onText(on: string, now: Date): string {
  const [year, month, day] = on.split('-');
  if (day) return dateText(dayDate(on), now);
  if (!month) return `${year}年`;
  return `${Number(year) === now.getFullYear() ? '' : `${year}年`}${Number(month)}月`;
}

/** 条件读成一句：说的是什么时候、在哪儿的写「只在……」，说的是哪一种的写「仅限……」；自己写清了的照原样 */
function onlyWhen(holds: string): string {
  if (/^(只|仅|除)/.test(holds)) return holds;
  const lead = /(时候|时|以前|以后|之前|之后|期间|里|内)$/.test(holds) ? '只在' : '仅限';
  return `${lead}${/^[\w]/.test(holds) ? ' ' : ''}${holds}`;
}

/** 一行后面绿的小字：只在什么时候算数、从哪天起、到哪天为止。happened：时间线上写着的那天，只是那天发生的一件事，不写「起」；
 *  带条件的、写着到哪天为止的、换掉过旧句的，都是从那天起才这样，照写。从哪天、到哪天是同一天的，只写那一天。那句话自己已经写着这个日子的不再写一遍 */
type Timed = Pick<Claim, 'holds' | 'since' | 'until' | 'short' | 'text' | 'was'>;
export function whenText({ holds, since, until, short, text, was }: Timed, happened: boolean, now: Date): string {
  const oneDay = until !== null && since === until;
  const said = withDates(saidOf({ short, text }), now).replace(/\s/g, ''), once = oneDay || (happened && !holds && !until && !was.length);
  const from = since && !said.includes(onText(since, now)) ? `${onText(since, now)}${once ? '' : '起'}` : '';
  return [holds && onlyWhen(holds), from, until && !oneDay && `到 ${onText(until, now)}为止`].filter(Boolean).join('，');
}

/** 事情就是那天发生的几句 */
export const happenedOn = (timeline: readonly Moment[], claims: readonly Claim[]): ReadonlySet<string> => {
  const since = new Map(claims.map((one) => [one.id, one.since]));
  return new Set(timeline.flatMap((one) => (one.published ? [] : one.claims.filter((id) => since.get(id) === one.on))));
};

/** 旧的那句下面写什么：到哪天为止，为什么 */
export function endText({ state, until, why }: Pick<Past, 'state' | 'until' | 'why'>, now: Date): string {
  const end = state === 'wrong' ? '说错了' : until ? `到 ${onText(until, now)}为止` : '不再算数';
  return [end, why && withDates(why, now)].filter(Boolean).join('，');
}

/** 一页上不算数了的几句：换成了现在这句的跟着它走；时间线上写着的在时间线里；两处都没有的，留在自己那一节的末尾 */
export function strayPast({ claims, past = [], timeline = [] }: Pick<Topic, 'claims'> & Partial<Pick<Topic, 'past' | 'timeline'>>): readonly Past[] {
  if (!past.length) return past;
  const shown = new Set([...claims.flatMap((one) => one.was), ...timeline.flatMap((one) => one.olds)]);
  return past.filter((one) => !shown.has(one.id));
}
