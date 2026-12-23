// 一个分类用哪个图标（待定第 32 张）：自己挑过的用挑的；没挑过的照名字自动配，名字里有名单里的哪个词就用哪个图标，一个都没有用标签。
// 名单、分组、关键词在 工具/分类图标名单.tsv（导出成 icons 的 categoryIconList），自动配和面板里的搜索用同一份。不用 AI、不联网。
// 自动配的不存资料库：改名跟着变，名单加了词、以前的分类也跟着准；存着的名字名单里没有了（删掉、改名了）当作没挑过。
import type { Category } from '../../bridge';
import { categoryIconList, type CategoryIconName, type IconName } from '../../icons';

export interface CategoryIcon {
  /** 存进资料库的名字 */
  name: string;
  icon: CategoryIconName;
  group: string;
  words: readonly string[];
  /** 读屏软件念的、悬停看的：第一个关键词 */
  label: string;
}

const plain = (word: string) => word.replace(/^~/, '');

export const CATEGORY_ICONS: readonly CategoryIcon[] = categoryIconList.map((one) => ({
  name: one.name,
  icon: `cat-${one.name}` as CategoryIconName,
  group: one.group,
  words: one.words.map(plain),
  label: plain(one.words[0]).toUpperCase() === 'AI' ? 'AI' : plain(one.words[0]),
}));

const BY_NAME = new Map(CATEGORY_ICONS.map((one) => [one.name, one]));

interface Hit {
  icon: CategoryIcon;
  weak: boolean;
  length: number;
  end: number;
}

/** 名字里有这个词的最后一处到第几个字为止；没有是 -1。英文词要是完整的一个词（「email」里不算有「ai」） */
function endOf(name: string, word: string): number {
  const latin = /^[a-z0-9]+$/.test(word);
  for (let at = name.lastIndexOf(word); at >= 0; at = at > 0 ? name.lastIndexOf(word, at - 1) : -1) {
    const end = at + word.length;
    if (!latin || !(/[a-z0-9]/.test(name[at - 1] ?? '') || /[a-z0-9]/.test(name[end] ?? ''))) return end;
  }
  return -1;
}

/** 照名字配得上的几个，最合适的在前：泛词（教程、工具）排在后面；词长的优先，一样长的后面的优先（「旅行攻略」是旅行，「AI 生图」是生图） */
export function iconsFor(name: string): CategoryIcon[] {
  const text = name.toLowerCase();
  const hits: Hit[] = [];
  categoryIconList.forEach((one, index) => {
    let best: Hit | null = null;
    for (const raw of one.words) {
      const word = plain(raw);
      const end = endOf(text, word);
      if (end < 0) continue;
      const hit = { icon: CATEGORY_ICONS[index]!, weak: raw.startsWith('~'), length: word.length, end };
      if (!best || order(hit, best) < 0) best = hit;
    }
    if (best) hits.push(best);
  });
  return hits.sort(order).map((hit) => hit.icon);
}

const order = (a: Hit, b: Hit) => Number(a.weak) - Number(b.weak) || b.length - a.length || b.end - a.end;

/** 面板里搜：关键词里有这几个字的（打「ai」不出「main」里的），前面开头就是的排前面 */
export function findIcons(query: string): CategoryIcon[] {
  const q = query.trim().toLowerCase();
  if (!q) return [...CATEGORY_ICONS];
  const starts = (one: CategoryIcon) => one.words.some((word) => word.startsWith(q));
  const has = (one: CategoryIcon) => one.words.some((word) => word.includes(q));
  return [...CATEGORY_ICONS.filter(starts), ...CATEGORY_ICONS.filter((one) => !starts(one) && has(one))];
}

/** 自己挑的是哪个；没挑过、挑的那个名单里没有了是 null */
export const pickedIcon = (category: Pick<Category, 'icon'>) => (category.icon === null ? null : (BY_NAME.get(category.icon) ?? null));

/** 这个分类画哪个图标 */
export function categoryIcon(category: Pick<Category, 'name' | 'icon'> | undefined): IconName {
  if (!category) return 'tag';
  return (pickedIcon(category) ?? iconsFor(category.name)[0])?.icon ?? 'tag';
}
