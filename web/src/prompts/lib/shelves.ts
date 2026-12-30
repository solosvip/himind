// 一类提示词怎么分组（规格「这一页长什么样」）：最上面是「最近」（七天里存的），再往下一个分类一组；七天过了自己落到它的分类里，
// 用户自己放进哪个分类的（filed）当场就去那一组：不然点开那个分类，刚放进去的不在里面。文字那一类没有「最近」：一存就去它的分类，当天的排在最前（怎么排是那一面墙的事）。
// 一类还不到二十格（视频、前端一格一样大，每组最后空出半排，到四十格才分）、正在搜、正在筛的时候不分，从新到旧一整面，侧栏也不列分类。空的分类不列；用户自己建的空着也列，不然刚建好就不见了。
// 一个合集（bundles）算一格，里面的一起走：七天里整个在「最近」，以后去里面最多的那个分类。搜着、筛着的时候不收，搜到哪条露哪条。
import type { Prompt, PromptCategory, PromptKind } from '../../bridge';
import { bundled, inside, isBundle, type Shelved } from './bundles';
import { hasAll } from './match';
import { tucked } from './steps';

/** 到这么多格才分组 */
const ENOUGH: Readonly<Record<PromptKind, number>> = { image: 20, video: 40, web: 40, text: 20 };
const enough = (cells: readonly Shelved[]) => cells.length > 0 && cells.length >= ENOUGH[inside(cells[0]!)[0]!.kind];
const RECENT_MS = 7 * 86_400_000;
export const RECENT = '最近';

/** 哪一组：「最近」，或者一个分类的编号 */
export type ShelfKey = 'recent' | number;

export interface Shelf {
  /** 不分组时是 null */
  key: ShelfKey | null;
  name: string;
  /** 一格格的，合集收成一格 */
  cells: readonly Shelved[];
  /** 一共有哪几条，照先后：合集里的都算上 */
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
/** 一条里能搜的字：题目、它做什么、全文（有中文的，中文也算）、模型、分类 */
function wordsOf(prompt: Prompt, category: string): string {
  const known = words.get(prompt);
  if (known?.category === category) return known.text;
  const text = [prompt.title, prompt.line, prompt.text, prompt.chinese?.text, prompt.model, category].filter(Boolean).join('\n');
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
  // 平时一套只露最后做成的那条；搜着、筛着时前几步也一条条露出来
  const loose = terms.length > 0 || starred || model !== null;
  return prompts.filter((one) => one.kind === kind && kept(one) && (!model || one.model === model) && (loose || !tucked(prompts, one)) && hit(one));
}

/** 这一类里的这些分不分组；flat：搜着、筛着 */
export const shelved = (some: readonly Prompt[], flat: boolean) => !flat && enough(bundled(some));

const shelf = (key: ShelfKey | null, name: string, cells: readonly Shelved[]): Shelf => ({ key, name, cells, prompts: cells.flatMap(inside) });

/** 去哪个分类：合集照里面最多的那个，一样多的照先出来的 */
function homeOf(one: Shelved): number {
  if (!isBundle(one)) return one.category;
  const counts = new Map<number, number>();
  for (const { category } of one.prompts) counts.set(category, (counts.get(category) ?? 0) + 1);
  return [...counts].reduce((best, next) => (next[1] > best[1] ? next : best))[0];
}

/** chosen 是一类里挑好的，categories 是这一类的分类 */
export function shelvesOf(chosen: readonly Prompt[], categories: readonly PromptCategory[], flat: boolean, now: Date): Shelf[] {
  if (!chosen.length) return [];
  const cells = flat ? chosen : bundled(chosen);
  if (flat || !enough(cells)) return [shelf(null, '', cells)];
  const since = now.getTime() - RECENT_MS, recent: Shelved[] = [], rest = new Map<number, Shelved[]>(categories.map((one) => [one.id, []]));
  // 分类刚删掉、名单还没跟上的，先放最后一组（「其他」）
  const last = rest.get(categories.at(-1)?.id ?? 0) ?? recent;
  for (const one of cells) {
    const { saved, filed, kind } = inside(one)[0]!;
    (kind !== 'text' && saved.getTime() >= since && !filed ? recent : (rest.get(homeOf(one)) ?? last)).push(one);
  }
  const listed = categories.filter(({ id, own }) => own || rest.get(id)!.length > 0).map(({ id, name }) => shelf(id, name, rest.get(id)!));
  return recent.length ? [shelf('recent', RECENT, recent), ...listed] : listed;
}

export const shelfName = (key: ShelfKey, categories: readonly PromptCategory[]): string =>
  key === 'recent' ? RECENT : (categories.find((one) => one.id === key)?.name ?? '');

/** 这一类里出现过的模型，用得多的在前 */
export function modelsOf(prompts: readonly Prompt[], kind: PromptKind): { name: string; count: number }[] {
  const counts = new Map<string, number>();
  for (const { kind: its, model } of prompts) if (its === kind && model) counts.set(model, (counts.get(model) ?? 0) + 1);
  return [...counts].map(([name, count]) => ({ name, count })).sort((a, b) => b.count - a.count);
}
