// 看原文那一页的题目写什么：总评；一条收藏拆出好几份的，挑和这个主题最有关系的那份写在题目上，别的几份列在下面。
import type { Original, OriginalNote, Standing } from '../../../bridge';
import { dateText, dayDate } from '../../../shared';

export type Entry = Original['entries'][number];

/** 要当心的几种：线、叶子画成红的 */
export const ALARMS: ReadonlySet<Standing> = new Set(['disputed', 'wrong', 'missing', 'outdated']);

/** 几份照先后：在这个主题里有批注的在前，再看写没写总评，再看批注多少；一样的照原来的先后 */
export function rankEntries({ entries, notes }: Pick<Original, 'entries' | 'notes'>, topic: string | undefined): Entry[] {
  const held = (entry: Entry) => notes.filter((note) => note.entry === entry.id);
  const score = (entry: Entry) => {
    const own = held(entry);
    return (own.some((note) => note.topic.id === topic) ? 2e6 : 0) + (entry.verdict ? 1e6 : 0) + own.length;
  };
  return [...entries].sort((a, b) => score(b) - score(a));
}

/** 最近一回是哪天查的；一处都没查过的是 null */
export const checkedOn = (notes: readonly Pick<OriginalNote, 'checked'>[]): string | null =>
  notes.flatMap((note) => note.checked.map((one) => one.on)).sort().at(-1) ?? null;

/** 叶子那一排的末尾：哪天查证的。只和自己别的收藏对过的没有日子，有总评就不写「未查证」；一句都没拆出来的也不写 */
export function checkedWords({ entries, notes }: Pick<Original, 'entries' | 'notes'>, today: Date): string | null {
  const day = checkedOn(notes);
  if (day) return `${dateText(dayDate(day), today)}查证`;
  return notes.length && !entries.some((one) => one.verdict) ? '未查证' : null;
}
