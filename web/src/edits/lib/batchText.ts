// 列着改动的地方（侧栏、列在一起的那一页）一批怎么写：叫什么、改了几处，按哪天分开。只算字，好单独测。
import type { EditSummary } from '../../bridge';
import { CHECK } from '../../nav';
import { dateText, dayText } from '../../shared';
import { turnedText } from './readEdits';

export const DOING = { sort: '正在整理', change: '正在修改', check: '正在检查' } as const;

/** 每日检查的几批都叫一个名字：带上哪天 */
export const nameOf = ({ kind, title, beganAt }: Pick<EditSummary, 'kind' | 'title' | 'beganAt'>, now: Date) =>
  kind === 'check' ? `${CHECK} · ${dateText(beganAt, now)}` : title;

/** 「改了 20 处，撤销了 1 处 · 4 处待选」；没做完的先说一声；一处都没改成的写「没有改动」 */
export function resultText({ state, done, undone, unsure }: EditSummary): string {
  const stopped = state === 'stopped' && '已停止', failed = state === 'failed' && '未完成';
  const said = [stopped || failed, turnedText({ done, undone }), unsure > 0 && `${unsure} 处待选`].filter(Boolean).join(' · ');
  return said || '没有改动';
}

export interface Day {
  name: string;
  batches: EditSummary[];
}

/** 新的在前的一串，按哪天分开 */
export function daysOf(batches: readonly EditSummary[], now: Date): Day[] {
  const days: Day[] = [];
  for (const one of batches) {
    const name = dayText(one.beganAt, now), last = days.at(-1);
    if (last?.name === name) last.batches.push(one);
    else days.push({ name, batches: [one] });
  }
  return days;
}
