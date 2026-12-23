// 原因在表里怎么排、怎么挪，一条收藏记着的那几个照什么顺序写
import type { Item, Reason } from '../../bridge';

/** 这一条记着的几个，照原因表的顺序；表里没有了的不写 */
export function shownReasons(item: Pick<Item, 'reasons'>, table: readonly Reason[]): Reason[] {
  return table.filter((one) => item.reasons?.includes(one.id));
}

/** 记上、去掉一个以后记着哪几个，照原因表的顺序 */
export function withReason(item: Pick<Item, 'reasons'>, id: number, add: boolean, table: readonly Reason[]): number[] {
  const next = new Set(item.reasons);
  if (add) next.add(id);
  else next.delete(id);
  return table.map((one) => one.id).filter((one) => next.has(one));
}

/** 往前、往后挪一格；到头了原样 */
export function shifted(table: readonly Reason[], id: number, by: -1 | 1): Reason[] {
  const from = table.findIndex((one) => one.id === id);
  const to = from + by;
  if (from < 0 || to < 0 || to >= table.length) return [...table];
  const next = table.toSpliced(from, 1);
  next.splice(to, 0, table[from]!);
  return next;
}
