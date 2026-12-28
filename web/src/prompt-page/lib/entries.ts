// 一类里一格格的东西（墙上的、文字那一列里的）：提示词、合集、正在来的收藏，各叫什么（key），照组摆好。
import type { Prompt } from '../../bridge';
import { isBundle, RECENT, type Bundle, type ComingItem, type Shelf, type Shelved } from '../../prompts';
import type { WallGroup } from './wallPlan';

/** 墙上的一格：一条提示词、一个合集，或者正在来的一条收藏 */
export interface Entry {
  key: string;
  prompt: Prompt | null;
  bundle: Bundle | null;
  coming: ComingItem | null;
  /** 摊开着的合集里面的几格；turn：是第几个摊开的 */
  spread?: readonly Entry[];
  turn?: number;
}

export const keyOf = (id: number) => `p${id}`;
export const comingKey = (item: number) => `c${item}`;
export const bundleKey = (key: string) => `b${key}`;

/** 分好组的，和正在来的摆在一起；spread 是摊开着哪几个合集 */
export function groupsOf(shelves: readonly Shelf[], coming: readonly ComingItem[], spread: readonly string[]): WallGroup<Entry>[] {
  const entryOf = (one: Shelved): Entry => {
    if (!isBundle(one)) return { key: keyOf(one.id), prompt: one, bundle: null, coming: null };
    const turn = spread.indexOf(one.key);
    return { key: bundleKey(one.key), prompt: null, bundle: one, coming: null, ...(turn >= 0 && { spread: one.prompts.map(entryOf), turn }) };
  };
  const groups = shelves.map(({ key, name, cells, prompts }) => ({ key, name, count: prompts.length, entries: cells.map(entryOf) }));
  if (!coming.length) return groups;
  // 正在来的摆在最前面；这会儿没有「最近」那一组的，给它们单开一组
  const first = coming.map((one): Entry => ({ key: comingKey(one.item), prompt: null, bundle: null, coming: one }));
  const [head, ...rest] = groups;
  if (head && (head.key === null || head.key === 'recent')) return [{ ...head, entries: [...first, ...head.entries] }, ...rest];
  return [{ key: head ? 'recent' : null, name: RECENT, count: 0, entries: first }, ...groups];
}

/** 从上到下一格格的：摊开着的合集后面接着里面的，不带正在来的 */
export const stopsOf = (groups: readonly WallGroup<Entry>[]): readonly Entry[] =>
  groups.flatMap((one) => one.entries).filter((one) => !one.coming).flatMap((one) => [one, ...(one.spread ?? [])]);

/** 一格记在 promptView 的 open 里时叫什么 */
export const openOf = ({ prompt, bundle }: Entry): number | string | null => prompt?.id ?? bundle?.key ?? null;

export const bundlesIn = (shelves: readonly Shelf[]): readonly Bundle[] => shelves.flatMap((one) => one.cells).filter(isBundle);

/** 摊开着哪几个：要看的那条（open）收在没摊开的合集里的，把那个合集也摊开。不用添的回原来那一份 */
export function withHome(spread: readonly string[], shelves: readonly Shelf[], open: number | string | null): readonly string[] {
  const home = typeof open === 'number' && bundlesIn(shelves).find((one) => one.prompts.some(({ id }) => id === open));
  return home && !spread.includes(home.key) ? [...spread, home.key] : spread;
}
