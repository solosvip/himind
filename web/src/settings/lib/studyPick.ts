// 「读取以前的收藏」里挑来源、分类（知识库第 39 张，StudyOlderSheet 用）：一样都没勾就是全部；勾了上一层分类，它的子分类跟着算在里面。只有计算。
import type { Category, StudyOlder, StudyPick } from '../../bridge';
import { branches } from '../../categories';

export const ALL: StudyPick = { sources: [], categories: [] };

/** 列出来的一个分类：几条没读过；under 是子分类，within 是跟着上一层一起勾上的 */
export interface CategoryChoice {
  category: Category;
  count: number;
  under: boolean;
  within: boolean;
}

/** 一条都没有的分类不列。先后照侧栏：各套接着排 */
export function categoryChoices(older: StudyOlder, categories: readonly Category[], picked: readonly number[]): CategoryChoice[] {
  const counts = new Map(older.categories.map(({ id, count }) => [id, count]));
  return branches(categories).flatMap(({ category, children }) => [
    { category, under: false, within: false },
    ...children.map((child) => ({ category: child, under: true, within: picked.includes(category.id) })),
  ]).flatMap((one) => (counts.get(one.category.id) ? [{ ...one, count: counts.get(one.category.id)! }] : []));
}

/** 勾上、去掉一个；勾上一层时，下面单独勾着的并进来 */
export function toggled<T>(list: readonly T[], id: T, next: boolean, under: readonly T[] = []): readonly T[] {
  const rest = list.filter((one) => one !== id && !(next && under.includes(one)));
  return next ? [...rest, id] : rest;
}

/** 上回挑的里头，现在还列着的 */
export function stillThere(picked: StudyPick | null, older: StudyOlder): StudyPick {
  if (!picked) return ALL;
  const has = <T,>(list: readonly { id: T }[]) => (id: T) => list.some((one) => one.id === id);
  return { sources: picked.sources.filter(has(older.sources)), categories: picked.categories.filter(has(older.categories)) };
}
