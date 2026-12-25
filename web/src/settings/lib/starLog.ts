// 同步记录写什么（GitHub这条线第 17 张，StarLogGroup 用）：一天一行收了的、一行归档的。只算字，好单独测。
import type { StarLogEntry } from '../../bridge';
import { countText, daysFrom } from '../../shared';
import { dayText } from './scheduleText';

/** 一行里最多写几个名字 */
const NAMES = 12;

export interface LogRow {
  key: string;
  label: string;
  desc: string;
}

/** 「作者/项目」只写项目 */
export const projectName = (full: string) => full.split('/').pop()!;

/** 照给的先后（最近的在前），同一天同一样的合成一行 */
export function logRows(entries: readonly StarLogEntry[], now: Date): LogRow[] {
  const groups = new Map<string, StarLogEntry[]>();
  for (const one of entries) {
    if (one.kind === 'failed') continue;
    const key = `${one.kind} ${daysFrom(one.at, now)}`;
    groups.set(key, [...(groups.get(key) ?? []), one]);
  }
  return [...groups].map(([key, list]) => {
    const { kind, at } = list[0]!;
    const names = list.slice(0, NAMES).map((one) => projectName(one.name)).join('、');
    return {
      key,
      label: `${dayText(at, now)}${kind === 'saved' ? '保存了' : '归档了'} ${countText(list.length, ' ')} 个`,
      desc: `${names}${list.length > NAMES ? ' 等' : ''}${kind === 'archived' ? '，已在 GitHub 上取消星标' : ''}`,
    };
  });
}
