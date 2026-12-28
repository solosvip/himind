// 五种列表和条目页里用得到的几种写法。
import type { EntryRow, Field } from '../../bridge';

/** 短栏里叫这个名字的那一栏写的什么 */
export const field = (fields: readonly Field[], name: string): string | undefined => fields.find((one) => one.name === name)?.text;

const ONE_TAKE = /一镜到底|one[- ]take|single continuous|one continuous|单镜头/i;

/** 视频提示词：整条多少秒、换几次镜头 */
export interface Film {
  seconds: number;
  /** 第几秒换镜头；一镜到底的没有 */
  cuts: readonly number[];
  oneTake: boolean;
}

export function filmOf(row: Pick<EntryRow, 'title' | 'take'>): Film | null {
  const seconds = row.take?.seconds;
  if (!seconds) return null;
  const oneTake = ONE_TAKE.test(`${row.title}${row.take?.text ?? ''}`);
  return { seconds, cuts: oneTake ? [] : (row.take?.cuts ?? []), oneTake };
}

/** 时间线上的竖道：开头、每次换镜头、结尾。秒数离前一个写出来的太近、或者会撞上结尾那个的不写 */
export function ticks({ seconds, cuts }: Film): { at: number; label: string | null }[] {
  const say = (at: number) => String(Math.round(at * 10) / 10);
  let last = -1;
  const inner = [0, ...cuts.filter((at) => at > 0 && at < seconds)].map((at) => {
    const x = at / seconds;
    const shown = at === 0 || (x - last > 0.065 && 1 - x > 0.1);
    if (shown) last = x;
    return { at, label: shown ? say(at) : null };
  });
  return [...inner, { at: seconds, label: `${say(seconds)} 秒` }];
}

/** 卡片下面那一行：适用模型 · 15 秒 · 一镜到底 */
export function facts(row: Pick<EntryRow, 'title' | 'take' | 'fields'>): string {
  const film = filmOf(row);
  const shots = film && film.cuts.length >= 2 ? `${film.cuts.length + 1} 个镜头` : '';
  return [field(row.fields, '适用模型'), film ? `${Math.round(film.seconds)} 秒` : '', film?.oneTake ? '一镜到底' : shots].filter(Boolean).join(' · ');
}

/** 每 100 个看到的人里几个存了；两个数缺一个就没有 */
export function savedRate(stats: { views: number | null; saves: number | null } | null): number | null {
  return stats?.views && stats.saves !== null ? (stats.saves / stats.views) * 100 : null;
}

/** 网址前面那几个不用念的去掉，只留站名 */
export const host = (url: string): string => url.replace(/^https?:\/\/(www\.)?/, '').split('/')[0] ?? '';

/** 标题照标点分成几段：折行落在标点后面，不把一个词劈成两半 */
export const phrases = (text: string): string[] => text.split(/(?<=[，。：；？！、])/);
