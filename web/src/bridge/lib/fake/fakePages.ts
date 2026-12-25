// 假外框照后台的样子回列表的三种请求（app/Sources/Agent/Library/ItemPages.swift、WindowRoutes.swift）：
// 一段（排第几、一共几条）、按编号再要几条、时间轴的条数，都能只要未读、标星的，只要一个分类里的（第 13 张工单）。数据是内存里一整张从新到旧排好的表，用下标算，不求快。
// 只要一个作者的（第 14 张工单）：和后台一样按发布时间从新到旧排，until、时间轴也数发布时间。
// 废纸篓里的（第 15 张工单）：列表、时间轴默认不要；trash=1 只要废纸篓里的。按编号再要几条（lookup）不管在不在废纸篓里都回。
// 搜索（第 18 张工单）：q 的几个词都要有（不分大小写），找的是正文、作者名字和 @账号（后台还找推文串、引用的，假数据里没有），
// 和检查放进去的 search_text（假的推文串、长文正文，只有假外框认）；搜到的每条带上搜到的那句（snippet，待定第 44 张，fakeSnippet）；
// from、to 是收藏时间；写了词时回话里不写一共几条（和后台一样，另外用 counts 数），写了作者也照保存时间排。
// order=name：按文件名排（第 33 张工单，文件列表）。filter=kb：进了知识库的（第 34 张，后台这一段还不认）。
import type { Category } from '../categoryProtocol';
import { COUNTS_PATH, ITEMS_PATH, LOOKUP_PATH, type WireItem } from '../protocol';
import { countedIn } from './fakeCategories';
import { fakeSnippet } from './fakeSnippet';

/** 检查放进去的、列表行上看不到的要搜的字（只有假外框认） */
type Searchable = WireItem & { search_text?: string };
const body = (item: Searchable) => `${item.author_name ?? item.author_handle}\n@${item.author_handle}\n${item.lead}\n${item.search_text ?? ''}`;

export interface FakeReply {
  status: number;
  body: unknown;
}

/** 这条路假外框认不认；认就回话。all 是全部分类：看上一层时连子分类里的一起给 */
export function answerList(items: readonly WireItem[], path: string, params: URLSearchParams, all: readonly Category[] = []): FakeReply | null {
  const source = params.get('source');
  const filter = params.get('filter');
  if ((path === ITEMS_PATH || path === COUNTS_PATH) && filter !== null && filter !== 'unread' && filter !== 'starred') {
    return { status: 400, body: { error: 'filter 只能是 unread、starred' } };
  }
  // 只要未读、标星的（第 12 张工单）：和后台一样，列表、时间轴都只数这一类
  const kept = (item: WireItem) => (filter === 'unread' ? !item.read : filter === 'starred' ? item.starred === true : true);
  const category = params.get('category');
  if ((path === ITEMS_PATH || path === COUNTS_PATH) && category !== null && category !== 'none' && !(Number(category) > 0)) return { status: 400, body: { error: 'category 要分类的编号，尚未归类写 none' } };
  // none 是尚未归类：一个分类都没进的（待定第 31 张）
  const inside = (item: WireItem) => {
    if (category === null) return true;
    if (category === 'none') return (item.categories ?? []).length === 0;
    return countedIn(item.categories, all).includes(Number(category));
  };
  const author = params.get('author');
  if ((path === ITEMS_PATH || path === COUNTS_PATH) && author !== null && (!author || source === null)) return { status: 400, body: { error: author ? 'author 要和 source 一起写' : 'author 要作者编号' } };
  const by = (item: WireItem) => author === null || item.author_id === author;
  const trash = params.get('trash') === '1' ? 'trash' : params.get('archived') === '1' ? 'archived' : 'wall';
  const binned = (item: WireItem) => (item.archived ? 'archived' : item.trashed ? 'trash' : 'wall') === trash;
  const words = (params.get('q') ?? '').toLowerCase().split(/\s+/).filter(Boolean);
  const from = params.has('from') ? Number(params.get('from')) : null;
  const to = params.has('to') ? Number(params.get('to')) : null;
  const searching = words.length > 0 || from !== null || to !== null;
  // 不搜时不碰每一条（十万条时每回都拼字、读时间，一次要慢几十毫秒，列表的速度检查就不准了）
  const found = !searching
    ? () => true
    : (item: WireItem) => {
        const text = body(item).toLowerCase();
        const saved = Date.parse(item.saved_at);
        return words.every((word) => text.includes(word)) && (from === null || saved >= from) && (to === null || saved < to);
      };
  const at: Time = author === null || searching ? 'saved_at' : 'published_at';
  const key = JSON.stringify([source, filter, category, author, trash, words, from, to, at, params.get('order')]);
  const list = remembered(items, key, () => {
    const list = items.filter((item) => (source === null || item.source === source) && kept(item) && inside(item) && by(item) && binned(item) && found(item));
    // 作者页按发布时间排（同一刻的编号大的在前）
    if (at === 'published_at') list.sort((a, b) => b.published_at.localeCompare(a.published_at) || b.id - a.id);
    // 文件按文件名排（第 33 张工单）：中文按拼音、数字按大小，同名的编号大的在前；位置照这个顺序算
    if (params.get('order') === 'name') list.sort((a, b) => (a.file?.name ?? a.lead).localeCompare(b.file?.name ?? b.lead, 'zh-Hans-CN', { numeric: true }) || b.id - a.id);
    return list;
  });
  if (path === ITEMS_PATH) return page(list, params, at, words.length === 0, words);
  if (path === LOOKUP_PATH) return lookup(items, params);
  if (path === COUNTS_PATH) return counts(list, params, at);
  return null;
}

// 一百万条时每回都把整张表过滤一遍要几十毫秒（速度检查量的就不是网页了）：同一张表、条数没变、条件一样，接着用上回过滤、排好的。
// 假外框改数据都是换一张新表（map、展开），只有新存一条是往最前面加（条数变了）；没有原地改某一条的
let last: { items: readonly WireItem[]; length: number; key: string; list: readonly WireItem[] } | null = null;
function remembered(items: readonly WireItem[], key: string, make: () => readonly WireItem[]): readonly WireItem[] {
  if (last && last.items === items && last.length === items.length && last.key === key) return last.list;
  const list = make();
  last = { items, length: items.length, key, list };
  return list;
}

/** 排序用的时间：作者页是发布时间，别的是保存时间 */
type Time = 'saved_at' | 'published_at';

/** counted：回话里写一共几条（搜词时不写） */
function page(list: readonly WireItem[], params: URLSearchParams, at: Time, counted: boolean, words: readonly string[]): FakeReply {
  const limit = Number(params.get('limit') ?? 50);
  const total = list.length;
  const snippets = (items: readonly Searchable[]) =>
    !words.length
      ? items
      : items.map((item) => {
          const snippet = fakeSnippet(body(item), words, new Set([item.author_name ?? item.author_handle, `@${item.author_handle}`]));
          return snippet ? { ...item, snippet } : item;
        });
  const slice = (start: number, end: number): FakeReply => ({ status: 200, body: { items: snippets(list.slice(start, end)), start, ...(counted ? { total } : {}) } });
  const find = (name: string) => {
    const id = Number(params.get(name));
    return list.findIndex((item) => item.id === id);
  };
  const gone: FakeReply = { status: 404, body: { error: '此收藏不存在，可能已被删除' } };
  if (params.has('before')) {
    const i = find('before');
    return i < 0 ? gone : slice(i + 1, i + 1 + limit);
  }
  if (params.has('after')) {
    const i = find('after');
    return i < 0 ? gone : slice(Math.max(0, i - limit), i);
  }
  if (params.has('around')) {
    const i = find('around');
    if (i < 0) return gone;
    // 前面一半、这一条和后面的；一头不够时另一头多取
    let above = Math.min(Math.floor((limit - 1) / 2), i);
    const below = Math.min(limit - above, total - i);
    if (above + below < limit) above = Math.min(limit - below, i);
    return slice(i - above, i + below);
  }
  if (params.has('until')) {
    const until = Number(params.get('until'));
    const older = (item: WireItem) => Date.parse(item[at]) < until;
    // 按时间从新到旧排着的，二分找第一条早于那一刻的（一百万条时一条条比要几百毫秒，速度检查量的就不是网页了）；按文件名排的照旧一条条找
    const i = params.get('order') === 'name' ? list.findIndex(older) : firstOlder(list, older);
    const start = i < 0 ? total : i;
    return slice(start, start + limit);
  }
  return slice(0, limit);
}

/** list 从新到旧排着，older 从某一条起一直成立：第一条成立的位置，都不成立是 -1 */
function firstOlder(list: readonly WireItem[], older: (item: WireItem) => boolean): number {
  let low = 0;
  let high = list.length;
  while (low < high) {
    const middle = (low + high) >> 1;
    const item = list[middle];
    if (item && older(item)) high = middle;
    else low = middle + 1;
  }
  return low < list.length ? low : -1;
}

function lookup(items: readonly WireItem[], params: URLSearchParams): FakeReply {
  const ids = new Set((params.get('ids') ?? '').split(',').map(Number));
  return { status: 200, body: { items: items.filter((item) => ids.has(item.id)) } };
}

function counts(list: readonly WireItem[], params: URLSearchParams, at: Time): FakeReply {
  const edges = (params.get('edges') ?? '').split(',').filter(Boolean).map(Number);
  const times = list.map((item) => Date.parse(item[at]));
  const counts = edges.slice(1).map((high, i) => {
    const low = edges[i] ?? high;
    return times.filter((at) => at >= low && at < high).length;
  });
  const body: Record<string, unknown> = { total: list.length, counts };
  const [newest] = list;
  const oldest = list.at(-1);
  if (newest && oldest) {
    body.newest = newest[at];
    body.oldest = oldest[at];
  }
  return { status: 200, body };
}
