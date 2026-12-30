// 一组搜索条件（第 18 张工单，新原型 搜索.js）：关键词、分类、作者、收藏时间。搜索结果页的地址里存的就是它（nav 的 searchPage），
// 写成一串（writeQuery）、读回来（readQuery）；来源是那一页的 source，不在这里。
// 收藏时间按收藏的日子算，一周从周一开始；from 含、to 不含（后台的 from、to 也是）。
// 结果页的标题把条件都写出来，一眼看得出在搜什么：搜索「词」 · 分类 · 作者 · 本周收藏的（来源看侧栏亮的是哪个）。
// 打开了语义搜索时（搜索第 05 张）面板多写两样：搜什么（what：文字、图片、视频、全部；这一张只有文字能选）、含不含评论（comments）。
// 写了 what、又有字的，结果页是按意思排好的（列表模块的 FeedScope.meaning）；没写 what 是关键词搜索，和以前一样。
import type { SearchFilter, SemanticWhat } from '../../bridge';

export const TIMES = ['今天', '昨天', '本周', '上周', '本月', '上个月', '今年', '去年'] as const;
export type TimeName = (typeof TIMES)[number];
/** 按意思搜时搜什么（搜索第 05、07 张） */
export const WHATS = ['文字', '图片', '视频', '全部'] as const;
export type WhatName = (typeof WHATS)[number];
/** 问后台时怎么写 */
export const WHAT_WIRE: Readonly<Record<WhatName, SemanticWhat>> = { 文字: 'text', 图片: 'image', 视频: 'video', 全部: 'all' };

export interface SearchQuery {
  /** 打的字，去掉了头尾空白；几个词用空格隔开，都要有 */
  q: string;
  category: number | null;
  /** 作者编号（作者只属于一个来源） */
  author: string | null;
  time: TimeName | null;
  /** 按意思搜时搜什么；没写是关键词搜索（没打开语义搜索时面板不写） */
  what: WhatName | null;
  /** 含评论：评论区里的也比（按意思搜时才有用） */
  comments: boolean;
}

export const NO_QUERY: SearchQuery = { q: '', category: null, author: null, time: null, what: null, comments: false };

const KEY = { q: 'q', category: '分类', author: '作者', time: '时间', what: '搜', comments: '含评论' } as const;

/** 有没有可搜的：有字，或者有分类、作者、时间 */
export const hasCondition = (query: SearchQuery) => query.q !== '' || query.category !== null || query.author !== null || query.time !== null;

export function writeQuery(query: SearchQuery): string {
  const params = new URLSearchParams();
  if (query.q.trim()) params.set(KEY.q, query.q.trim());
  if (query.category !== null) params.set(KEY.category, String(query.category));
  if (query.author !== null) params.set(KEY.author, query.author);
  if (query.time !== null) params.set(KEY.time, query.time);
  if (query.what !== null) params.set(KEY.what, query.what);
  if (query.what !== null && query.comments) params.set(KEY.comments, '1');
  return params.toString();
}

/** 读不懂的那一项当没写（不让整页打不开） */
export function readQuery(text: string): SearchQuery {
  const params = new URLSearchParams(text);
  const category = Number(params.get(KEY.category));
  const time = params.get(KEY.time);
  const what = WHATS.find((one) => one === params.get(KEY.what)) ?? null;
  return {
    q: (params.get(KEY.q) ?? '').trim(),
    category: Number.isInteger(category) && category > 0 ? category : null,
    author: params.get(KEY.author) || null,
    time: TIMES.find((one) => one === time) ?? null,
    what,
    comments: what !== null && params.get(KEY.comments) === '1',
  };
}

/** 收藏时间那一段：从哪天零点（含）到哪天零点（不含），照本机的日子 */
export function timeRange(time: TimeName, now: Date): { from: Date; to: Date } {
  const today = new Date(now.getFullYear(), now.getMonth(), now.getDate());
  const day = (n: number) => new Date(today.getFullYear(), today.getMonth(), today.getDate() + n);
  const monday = -((today.getDay() + 6) % 7);
  const year = today.getFullYear();
  const month = today.getMonth();
  const [from, to] = {
    今天: [day(0), day(1)],
    昨天: [day(-1), day(0)],
    本周: [day(monday), day(monday + 7)],
    上周: [day(monday - 7), day(monday)],
    本月: [new Date(year, month, 1), new Date(year, month + 1, 1)],
    上个月: [new Date(year, month - 1, 1), new Date(year, month, 1)],
    今年: [new Date(year, 0, 1), new Date(year + 1, 0, 1)],
    去年: [new Date(year - 1, 0, 1), new Date(year, 0, 1)],
  }[time] as [Date, Date];
  return { from, to };
}

/** 交给后台的那几样（分类、作者照列表原来的写法另外给） */
export function searchFilter(query: SearchQuery, now: Date): SearchFilter {
  return { ...(query.q ? { q: query.q } : {}), ...(query.time ? timeRange(query.time, now) : {}) };
}

/** 拆成这么多截才算一句话，和后台的 AskedWords.enough 一个数 */
const SENTENCE = 5;

/** 打的是一句话，不是一两个词、人名：汉字两个字一截，英文、数字一个词一截。一句话照后台排好的先后列，没开语义搜索也是（搜索第 10 张） */
export function isSentence(q: string): boolean {
  let pieces = 0;
  for (const [run, han] of q.matchAll(/(\p{Script=Han}+)|(?:(?!\p{Script=Han})[\p{L}\p{N}])+/gu)) pieces += han ? Math.max(1, run.length - 1) : 1;
  return pieces >= SENTENCE;
}

/** 打的字拆成词（标黄用）：空格隔开 */
export const searchWords = (q: string) => q.split(/\s+/).filter(Boolean);

export interface QueryNames {
  category(id: number): string | undefined;
  author(id: string): string | undefined;
}

export function searchTitle(query: SearchQuery, names: QueryNames): string {
  const parts = [
    query.q && `搜索「${query.q}」`,
    query.category !== null && (names.category(query.category) ?? '分类'),
    query.author !== null && (names.author(query.author) ?? '作者'),
    query.time && `${query.time}收藏的`,
    query.what !== null && query.comments && '含评论',
  ];
  return parts.filter(Boolean).join(' · ') || '搜索';
}
