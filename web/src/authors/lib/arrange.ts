// 作者怎么排（照新原型 作者目录.js、范围栏.js）：作者目录按名字（分字母）、最近收藏、收藏最多排，打字筛选；侧栏只列置顶的。
// 按名字排按完整拼音比（和通讯录一样，「阿白…」都在「阿北…」前面，Ada 在 Alex 前面）；分在哪个字母下用后台给的 letter。
import type { Author } from '../../bridge';

export type DirectorySort = 'name' | 'recent' | 'most';

/** 一节：按名字排时一个字母一节；别的排法不分字母（letter 是 null），几十个一节，好让看不见的那几节先不排版 */
export interface Section {
  letter: string | null;
  authors: Author[];
}

/** 不按名字排时一节几个 */
const CHUNK = 60;
/** 最常收藏那一排几个 */
const TOP = 12;

const byName = new Intl.Collator('zh-Hans-CN-u-co-pinyin', { sensitivity: 'base', numeric: true });
const recentFirst = (a: Author, b: Author) => b.lastSaved.getTime() - a.lastSaved.getTime();

/** 筛选：名字、@账号里有这几个字，或者拼音首字母里有（打 gjxam 找到「工具箱阿木」）；q 已经去掉头尾空白、小写 */
export function matches(author: Author, q: string): boolean {
  return !q || author.name.toLowerCase().includes(q) || author.handle.toLowerCase().includes(q) || author.initials.includes(q);
}

export function arrange(authors: readonly Author[], q: string, sort: DirectorySort): Section[] {
  const list = authors.filter((author) => matches(author, q));
  if (sort !== 'name') {
    list.sort(sort === 'recent' ? recentFirst : (a, b) => b.count - a.count || recentFirst(a, b));
    const sections: Section[] = [];
    for (let i = 0; i < list.length; i += CHUNK) sections.push({ letter: null, authors: list.slice(i, i + CHUNK) });
    return sections;
  }
  const groups = new Map<string, Author[]>();
  for (const author of list.sort((a, b) => byName.compare(a.name, b.name))) {
    const group = groups.get(author.letter);
    if (group) group.push(author);
    else groups.set(author.letter, [author]);
  }
  return [...groups.keys()].sort(letterOrder).map((letter) => ({ letter, authors: groups.get(letter)! }));
}

/** A～Z，# 在最后 */
export function letterOrder(a: string, b: string): number {
  return a === b ? 0 : a === '#' ? 1 : b === '#' ? -1 : a < b ? -1 : 1;
}

/** 最常收藏的那一排 */
export const topAuthors = (authors: readonly Author[]) => [...authors].sort((a, b) => b.count - a.count || recentFirst(a, b)).slice(0, TOP);

/** 侧栏列哪些：只列置顶的，最近收藏的在上；别的去「全部作者」里找（界面整理第 04 张） */
export const pinnedAuthors = (authors: readonly Author[]) => authors.filter((author) => author.pinned).sort(recentFirst);
