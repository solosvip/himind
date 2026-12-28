// 一类提示词怎么分组（规格「这一页长什么样」）：最上面是「最近」（七天里存的），再往下一个分类一组；七天过了自己落到它的分类里，
// 用户自己放进哪个分类的（filed）当场就去那一组：不然点开那个分类，刚放进去的不在里面。
// 一类还不到二十条、正在搜、正在筛的时候不分，从新到旧一整面，侧栏也不列分类。空的分类不列；用户自己建的空着也列，不然刚建好就不见了。
import type { Prompt, PromptCategory, PromptKind } from '../../bridge';
import { hasAll } from './match';

/** 到这么多条才分组 */
const ENOUGH = 20;
const RECENT_MS = 7 * 86_400_000;
export const RECENT = '最近';

/** 哪一组：「最近」，或者一个分类的编号 */
export type ShelfKey = 'recent' | number;

export interface Shelf {
  /** 不分组时是 null */
  key: ShelfKey | null;
  name: string;
  prompts: readonly Prompt[];
}

/** 挑哪些 */
export interface Choice {
  /** 搜的词（termsOf 拆好的） */
  terms: readonly string[];
  starred: boolean;
  model: string | null;
}

const words = new WeakMap<Prompt, { category: string; text: string }>();
/** 一条里能搜的字：题目、它做什么、全文、模型、分类 */
function wordsOf(prompt: Prompt, category: string): string {
  const known = words.get(prompt);
  if (known?.category === category) return known.text;
  const text = [prompt.title, prompt.line, prompt.text, prompt.model, category].filter(Boolean).join('\n');
  words.set(prompt, { category, text });
  return text;
}

/** stay：只看标星时刚取消了星的，先留在原处 */
export function choose(
  prompts: readonly Prompt[], kind: PromptKind, { terms, starred, model }: Choice, categories: readonly PromptCategory[], stay?: ReadonlySet<number>,
): Prompt[] {
  const names = new Map(categories.map((one) => [one.id, one.name]));
  const hit = (one: Prompt) => !terms.length || hasAll(wordsOf(one, names.get(one.category) ?? ''), terms);
  const kept = (one: Prompt) => !starred || one.starred || stay?.has(one.id) === true;
  return prompts.filter((one) => one.kind === kind && kept(one) && (!model || one.model === model) && hit(one));
}

/** 这么多条分不分组；flat：搜着、筛着 */
export const shelved = (count: number, flat: boolean) => !flat && count >= ENOUGH;

/** chosen 是一类里挑好的，categories 是这一类的分类 */
export function shelvesOf(chosen: readonly Prompt[], categories: readonly PromptCategory[], flat: boolean, now: Date): Shelf[] {
  if (!chosen.length) return [];
  if (!shelved(chosen.length, flat)) return [{ key: null, name: '', prompts: chosen }];
  const since = now.getTime() - RECENT_MS, recent: Prompt[] = [], rest = new Map<number, Prompt[]>(categories.map((one) => [one.id, []]));
  // 分类刚删掉、名单还没跟上的，先放最后一组（「其他」）
  const last = rest.get(categories.at(-1)?.id ?? 0) ?? recent;
  for (const one of chosen) (one.saved.getTime() >= since && !one.filed ? recent : (rest.get(one.category) ?? last)).push(one);
  const listed = categories.filter(({ id, own }) => own || rest.get(id)!.length > 0).map(({ id, name }) => ({ key: id, name, prompts: rest.get(id)! }));
  return recent.length ? [{ key: 'recent', name: RECENT, prompts: recent }, ...listed] : listed;
}

export const shelfName = (key: ShelfKey, categories: readonly PromptCategory[]): string =>
  key === 'recent' ? RECENT : (categories.find((one) => one.id === key)?.name ?? '');

/** 这一类里出现过的模型，用得多的在前 */
export function modelsOf(prompts: readonly Prompt[], kind: PromptKind): { name: string; count: number }[] {
  const counts = new Map<string, number>();
  for (const { kind: its, model } of prompts) if (its === kind && model) counts.set(model, (counts.get(model) ?? 0) + 1);
  return [...counts].map(([name, count]) => ({ name, count })).sort((a, b) => b.count - a.count);
}
