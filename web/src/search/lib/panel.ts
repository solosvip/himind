// 搜索面板里写条件（第 18 张工单，新原型 搜索面板.js）：这些都是纯函数，面板（SearchPanel）照它们画、照它们改。
// 从哪里打开，框里就先放好哪里的条件（queryHere）：X 的全部是「X」，分类页再加分类，作者页再加作者，结果页上是现在搜的这些；
// 废纸篓、作者目录、设置没有（工具栏上不出放大镜，⌘F 在那里搜全部）。
// 条件是框里的胶囊；框下面一排「＋来源 ＋分类 ＋作者 ＋收藏时间」（addable），点了在下面列出能挑的、打字能筛（options）；
// 直接打字时也提示对得上的作者、分类、来源、时间（suggest；@ 开头只给作者，# 开头只给分类）。
// 图片、GitHub 的分类是自己的一套（图片页第 02 张）：挑了来源只给它用的那一套；没挑时都给，它们的写成「图片 › 海报」，挑了连来源一起放上。
// 只收过一个来源时不给「＋来源」、也不提示来源（只有一个可挑，挑了等于没挑），搜全部就是搜它（2026-11-18 定，记在清单 25）。
// 收过几个来源、框里没有来源胶囊时是全部来源一起搜，结果页是 ALL_SOURCES 那一页（搜索第 08 张，resultSource）；从那一页打开时框里也没有来源胶囊。
import { authorMatches } from '../../authors';
import { categorySet, type Author, type Category } from '../../bridge';
import { categoryPath } from '../../categories';
import { authorOf, categoryOf, inArchive, inDirectory, inSettings, inTrash, searchText, type Page } from '../../nav';
import { pangu } from '../../shared';
import { ALL_SOURCES } from '../../sources';
import { NO_QUERY, readQuery, TIMES, type SearchQuery, type TimeName } from './query';

/** 面板里的条件：比结果页多一个来源（结果页的来源是那一页的 source） */
export interface PanelQuery extends SearchQuery {
  source: string | null;
}

export const BLANK: PanelQuery = { ...NO_QUERY, source: null };

export function queryHere(page: Page): PanelQuery | null {
  if (inSettings(page) || inTrash(page) || inArchive(page) || inDirectory(page)) return null;
  const text = searchText(page);
  if (text !== null) return { ...readQuery(text), source: page.source === ALL_SOURCES.id ? null : page.source };
  const category = categoryOf(page);
  if (category !== null) return { ...BLANK, source: page.source, category };
  const author = authorOf(page);
  if (author !== null) return { ...BLANK, source: page.source, author };
  return page.path.length === 0 ? { ...BLANK, source: page.source } : null;
}

/** 回车去哪个来源的结果页：挑了来源去它的；没挑、收过几个来源时全部来源一起搜；只收过一个时是 fallback（眼前那个来源） */
export const resultSource = (query: PanelQuery, data: PanelData, fallback: string) => query.source ?? (data.sources.length > 1 ? ALL_SOURCES.id : fallback);

export type Kind = 'source' | 'category' | 'author' | 'time';
export const KIND_NAME: Record<Kind, string> = { source: '来源', category: '分类', author: '作者', time: '收藏时间' };
const KINDS: readonly Kind[] = ['source', 'category', 'author', 'time'];

export interface PanelSource {
  id: string;
  name: string;
  /** 这个来源的内容有没有作者（自己拖进来的视频、文件没有） */
  hasAuthors: boolean;
}

export interface PanelData {
  /** 收过东西的来源，照侧栏的顺序 */
  sources: readonly PanelSource[];
  categories: readonly Category[];
  /** 各来源的作者 */
  authors: readonly { source: string; author: Author }[];
  /** 打开了语义搜索（下好了、开着，搜索第 05 张）：面板多一排「文字 / 图片 / 视频 / 全部」和「含评论」 */
  semantic: boolean;
}

export type Suggestion =
  | { kind: 'source'; source: PanelSource }
  /** path：子分类连着上一层写（「生图提示词 › 人像」）；没挑来源时，图片、GitHub 自己那一套的前面写上来源 */
  | { kind: 'category'; category: Category; path: string }
  | { kind: 'author'; source: string; author: Author }
  | { kind: 'time'; time: TimeName };

const isSet = (query: PanelQuery, kind: Kind) => query[kind] !== null;

export function canHave(kind: Kind, query: PanelQuery, data: PanelData): boolean {
  if (kind === 'source') return data.sources.length > 1;
  if (kind === 'author') return data.sources.some((one) => one.hasAuthors && (query.source === null || one.id === query.source));
  return true;
}

/** 框下面那一排「＋」：还没挑、挑得了的 */
export const addable = (query: PanelQuery, data: PanelData) => KINDS.filter((kind) => !isSet(query, kind) && canHave(kind, query, data));

/** 打拼音首字母也找得到收藏时间 */
const TIME_KEYS: Record<TimeName, string> = {
  今天: 'jt jintian',
  昨天: 'zt zuotian',
  本周: 'bz benzhou',
  上周: 'sz shangzhou',
  本月: 'by benyue',
  上个月: 'sgy shanggeyue',
  今年: 'jn jinnian',
  去年: 'qn qunian',
};

/** 换成别的来源以后，挑着的分类还算不算：两个来源用同一套才算（没挑来源当共用的） */
const sameSet = (a: string | null, b: string | null) => categorySet(a ?? '') === categorySet(b ?? '');

/** 这个分类现在能不能挑：挑了来源的要是它用的那一套；没挑的，图片、GitHub 自己的要收过它们的东西 */
const fits = ({ source }: Category, query: PanelQuery, data: PanelData) =>
  query.source === null ? !source || data.sources.some((one) => one.id === source) : (source ?? null) === categorySet(query.source);

/** 能挑的某一种条件；text 是筛的字 */
export function options(kind: Kind, text: string, query: PanelQuery, data: PanelData): Suggestion[] {
  const t = text.trim().toLowerCase();
  if (kind === 'source') return data.sources.filter((one) => one.id !== query.source && one.name.toLowerCase().includes(t)).map((source) => ({ kind, source }));
  if (kind === 'time') return TIMES.filter((time) => time !== query.time && (time.includes(t) || TIME_KEYS[time].split(' ').some((key) => key.startsWith(t)))).map((time) => ({ kind, time }));
  // 分类：名字、拼音首字母（后台算的，第 19 张工单）对得上的
  if (kind === 'category') {
    const said = (one: Category) => one.name.toLowerCase().includes(t) || one.initials.includes(t);
    const found = data.categories.filter((one) => fits(one, query, data) && one.id !== query.category && said(one));
    const whose = ({ source }: Category) => (source && query.source === null ? `${data.sources.find((one) => one.id === source)!.name} › ` : '');
    return found.map((category) => ({ kind, category, path: whose(category) + categoryPath(category, data.categories) }));
  }
  // 作者：有来源时只在这个来源里找；名字、拼音首字母打头就对得上的、置顶的排前面，再按收藏多少
  const head = (author: Author) => (t && (author.name.toLowerCase().startsWith(t) || author.initials.startsWith(t)) ? 0 : 1) - (author.pinned ? 0.5 : 0);
  return data.authors
    .filter((one) => (query.source === null || one.source === query.source) && one.author.id !== query.author && authorMatches(one.author, t))
    .sort((a, b) => head(a.author) - head(b.author) || b.author.count - a.author.count)
    .map((one) => ({ kind, ...one }));
}

/** @ 开头只找作者，# 开头只找分类 */
export function prefixKind(text: string): Kind | null {
  const t = text.trim();
  return t.startsWith('@') ? 'author' : t.startsWith('#') ? 'category' : null;
}

/** 下面列出来的：正在挑某一种（picking）时是那一种；@、# 开头是作者、分类；直接打字时各种对得上的混在一起，前几个 */
export function suggest(text: string, picking: Kind | null, query: PanelQuery, data: PanelData): Suggestion[] {
  const t = text.trim();
  const only = picking ?? prefixKind(t);
  if (only) return canHave(only, query, data) ? options(only, picking ? t : t.slice(1), query, data).slice(0, 30) : [];
  if (!t) return [];
  const some = (kind: Kind, n: number) => (canHave(kind, query, data) ? options(kind, t, query, data).slice(0, n) : []);
  return [...some('author', 4), ...some('category', 3), ...some('source', 2), ...some('time', 2)];
}

/** 挑了一个：作者、图片和 GitHub 自己的分类连带来源；换了来源，原来的作者不算了，不是同一套的分类也不算了 */
export function choose(query: PanelQuery, picked: Suggestion): PanelQuery {
  switch (picked.kind) {
    case 'author':
      return { ...query, source: picked.source, author: picked.author.id };
    case 'category':
      return { ...query, source: picked.category.source ?? query.source, category: picked.category.id };
    case 'source':
      return {
        ...query,
        source: picked.source.id,
        author: picked.source.id === query.source ? query.author : null,
        category: sameSet(picked.source.id, query.source) ? query.category : null,
      };
    case 'time':
      return { ...query, time: picked.time };
  }
}

/** 去掉一个条件：来源去掉，它的作者、它自己那一套的分类跟着去掉 */
export function remove(query: PanelQuery, kind: Kind): PanelQuery {
  if (kind !== 'source') return { ...query, [kind]: null };
  return { ...query, source: null, author: null, category: sameSet(query.source, null) ? query.category : null };
}

/** 光标在最前面按删除键：去掉最后一个胶囊（胶囊的顺序是来源、分类、作者、时间）；没有胶囊是 null */
export function dropLast(query: PanelQuery): PanelQuery | null {
  const last = [...KINDS].reverse().find((kind) => isSet(query, kind));
  return last ? remove(query, last) : null;
}

export interface PanelNames {
  source(id: string): string | undefined;
  category(id: number): string | undefined;
  author(id: string): string | undefined;
}

/** 框里没字时的占位：说清楚现在会在哪里搜 */
export function placeholder(query: PanelQuery, picking: Kind | null, names: PanelNames): string {
  if (picking) return `选择${KIND_NAME[picking]}，可输入文字筛选`;
  if (query.author !== null) return `在「${names.author(query.author) ?? '作者'}」的内容中搜索`;
  if (query.category !== null) return `在「${names.category(query.category) ?? '分类'}」中搜索`;
  if (query.source !== null) return pangu(`在${names.source(query.source) ?? '此处'}中搜索`);
  if (query.time !== null) return `在${query.time}收藏的内容中搜索`;
  return '搜索全部内容';
}

/** 下面一行的名字 */
export function suggestionName(one: Suggestion): string {
  return one.kind === 'author' ? one.author.name : one.kind === 'category' ? one.path : one.kind === 'time' ? one.time : one.source.name;
}
