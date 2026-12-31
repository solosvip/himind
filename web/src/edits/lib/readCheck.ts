// 每日检查那张单子怎么摆、最上面那句怎么写（纯函数）：收藏、提示词、知识库各一组，只有一样的不写组名；几处还等着点。
import type { CheckSheet, EditBatch, EditLooked, EditRow } from '../../bridge';
import { dateText, daysFrom } from '../../shared';

export interface CheckGroup {
  name: string;
  rows: EditRow[];
}

const GROUPS: readonly [name: string, holds: (row: EditRow) => boolean][] = [
  ['收藏', (row) => row.item !== null],
  ['提示词', (row) => row.prompt !== null],
  ['知识库', (row) => row.known !== null],
];

export const groupsOf = ({ rows }: Pick<EditBatch, 'rows'>): CheckGroup[] =>
  GROUPS.map(([name, holds]) => ({ name, rows: rows.filter(holds) })).filter((one) => one.rows.length > 0);

export const askedIn = ({ rows }: Pick<EditBatch, 'rows'>): number[] => rows.filter((one) => one.state === 'asked').map((one) => one.id);

/** 看了哪些：「20 条新收藏、3 条新提示词、6 句知识库新内容」；没有的那样不写 */
export function lookedText({ items, prompts, claims }: EditLooked): string {
  return [items > 0 && `${items} 条新收藏`, prompts > 0 && `${prompts} 条新提示词`, claims > 0 && `${claims} 句知识库新内容`].filter(Boolean).join('、');
}

const NONE: EditLooked = { items: 0, prompts: 0, claims: 0, more: false };

/** 最上面那句：看了什么，几处等着点；正在看的、没看完的说清楚 */
export function checkText(batch: Pick<EditBatch, 'state' | 'problem' | 'looked' | 'rows'>): string {
  const { state, problem, rows } = batch, looked = lookedText(batch.looked ?? NONE), left = askedIn(batch).length;
  const seen = looked ? ` ${looked}` : '新存的内容', below = left ? `${left} 处可能有误` : rows.length ? '列出的都已处理' : '没有发现问题';
  if (state === 'running') return `正在检查${seen}……`;
  if (state === 'done') return `已检查${seen}，${below}。${batch.looked?.more ? '其余的下次检查。' : ''}`;
  const why = state === 'failed' ? `：${(problem ?? '模型没有回应').replace(/。$/, '')}。1 小时后自动重试` : '，稍后继续';
  return `没有检查完${why}。${rows.length ? `${below}。` : ''}`;
}

/** 这张单子以后又看过、没有新内容的：写最后是哪天看的；同一天的不写 */
export function laterText({ beganAt }: Pick<EditBatch, 'beganAt'>, { checkedAt }: Pick<CheckSheet, 'checkedAt'>, now: Date): string | null {
  return checkedAt && daysFrom(checkedAt, beganAt) > 0 ? `${dateText(checkedAt, now)}再次检查，没有新内容。` : null;
}
