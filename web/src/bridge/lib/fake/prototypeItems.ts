// 把新原型的编造数据（新原型/数据-收藏.js 放在 window.HMC 上的）换成后台回列表的样子（第 13 张决策票：假外框直接读它）。
// 这一张只列 X：新原型里来源是 tweet 的那些。编号从 1 排起，网址照 X 的样子编一个。
import type { Category } from '../categoryProtocol';
import type { WireItem } from '../protocol';
import { fakeInitials } from './fakeCategories';
import type { PrototypeAuthor, PrototypeExtras } from './fakeDetail';
import { face, picture } from './pictures';

interface PrototypeItem {
  /** 新原型里的编号（t05），知识库条目的出处写的是它 */
  id?: string;
  source: string;
  author: string;
  /** 「2026-10-18 09:42」，本地时间 */
  saved: string;
  published: string;
  text: string;
  /** 配图：src 是网上的（检查不用），w、h 是原图多大 */
  images?: { w: number; h: number }[];
  /** 互动数；view 写成「41万」这样 */
  stats?: { reply?: number; repost?: number; like?: number; view?: number | string };
  thread?: PrototypeExtras['thread'];
  replies?: PrototypeExtras['replies'];
  /** 新原型读数据时照 status（未读、已读、标星、不要了）算好的 */
  read?: boolean;
  starred?: boolean;
  trashed?: boolean;
  /** 在哪几个分类里（新原型的分类编号，比如 c-prompt） */
  cats?: string[];
  /** 还在整理、抓取失败（第 34 张工单；done 是好了） */
  proc?: string;
}

interface PrototypeCategory {
  id: string;
  name: string;
}

/** 新原型的分类照它的顺序编号（从 1 起），和后台一样各来源共用一套；拼音首字母照假外框认得的字算 */
export function prototypeCategories(data: unknown): Category[] {
  const all = (data as { categories?: PrototypeCategory[] } | undefined)?.categories ?? [];
  return all.map((one, index) => ({ id: index + 1, name: one.name, initials: fakeInitials(one.name), icon: null, parent: null }));
}

/** 详情用的：每条（按列表的编号）的推文串、评论，和作者名单 */
export function prototypeExtras(data: unknown): { extras: Map<number, PrototypeExtras>; authors: Record<string, PrototypeAuthor> } {
  const prototype = data as { items?: PrototypeItem[]; authors?: Record<string, PrototypeAuthor> } | undefined;
  const extras = new Map<number, PrototypeExtras>();
  (prototype?.items ?? [])
    .filter((item) => item.source === 'tweet')
    .forEach((item, index) => extras.set(index + 1, { thread: item.thread ?? [], replies: item.replies ?? [] }));
  return { extras, authors: prototype?.authors ?? {} };
}

/** 后几段才接的（第 34 张工单，?sources=all 时用）：新原型里推文的编号（t05）对应假外框的哪个编号，哪几条还在整理、抓取失败 */
export function prototypeLater(data: unknown): { ids: Map<string, number>; proc: Map<number, 'running' | 'failed'> } {
  const tweets = ((data as { items?: PrototypeItem[] } | undefined)?.items ?? []).filter((item) => item.source === 'tweet');
  const ids = new Map<string, number>();
  const proc = new Map<number, 'running' | 'failed'>();
  tweets.forEach((item, index) => {
    if (item.id) ids.set(item.id, index + 1);
    if (item.proc === 'running' || item.proc === 'failed') proc.set(index + 1, item.proc);
  });
  return { ids, proc };
}

export function prototypeItems(data: unknown): WireItem[] {
  const prototype = data as { items?: PrototypeItem[]; authors?: Record<string, PrototypeAuthor> } | undefined;
  const items = prototype?.items;
  if (!Array.isArray(items)) throw new Error('新原型的编造数据里没有 items');
  const authors = prototype?.authors ?? {};
  const known = ((data as { categories?: PrototypeCategory[] }).categories ?? []).map((one) => one.id);
  return items
    .filter((item) => item.source === 'tweet')
    .map((item, index) => {
      const id = index + 1;
      const author = authors[item.author];
      return {
        id,
        source: 'x',
        url: `https://x.com/${item.author}/status/${id}`,
        // 新原型的作者按名单里的键认（相当于账号编号）
        author_id: item.author,
        author_handle: item.author,
        author_name: author?.name ?? item.author,
        avatar: author?.pic == null ? null : face(author.pic),
        lead: item.text,
        media: (item.images ?? []).slice(0, 4).map((image, n) => ({ kind: 'image' as const, width: image.w, height: image.h, thumb: picture(id * 7 + n, image.w, image.h) })),
        stats: item.stats ? { replies: item.stats.reply ?? null, reposts: item.stats.repost ?? null, likes: item.stats.like ?? null, views: countOf(item.stats.view) } : null,
        saved_at: localTime(item.saved),
        published_at: localTime(item.published),
        read: item.read ?? false,
        starred: item.starred ?? false,
        // 新原型里「不要了」的那条在废纸篓里（第 15 张工单）
        ...(item.trashed ? { trashed: true } : {}),
        // 照侧栏的顺序（新原型的分类顺序），和后台一样
        categories: known.map((cat, n) => (item.cats?.includes(cat) ? n + 1 : 0)).filter((n) => n > 0),
      };
    })
    .sort((a, b) => b.saved_at.localeCompare(a.saved_at));
}

/** 「41万」「2.1万」「860」读成数 */
function countOf(value: number | string | undefined): number | null {
  if (typeof value === 'number') return value;
  if (typeof value !== 'string') return null;
  const match = value.match(/^(\d+(?:\.\d+)?)(万)?$/);
  if (!match) throw new Error(`新原型里的互动数读不懂：${value}`);
  return Math.round(Number(match[1]) * (match[2] ? 10_000 : 1));
}

function localTime(text: string): string {
  const at = new Date(text.replace(' ', 'T'));
  if (Number.isNaN(at.getTime())) throw new Error(`新原型里的时间读不懂：${text}`);
  return at.toISOString();
}

const DAY = 24 * 60 * 60 * 1000;

/** 编 1 万条时整张大约跨几年：比它多的按比例压紧，整张还是这么多年（10 万条时一天几十条，和真用的人差不多），不一路编回几十年前 */
const DENSE_FROM = 10000;

/** 压测（检查长列表接着装用，网址后面加 ?many=条数）：把推文一轮一轮往前复制到 count 条；每一轮整轮挪到上一轮最早那条之前一天，编号接着往上排。
 *  多于 1 万条时，离最新那条的时间都按 1 万 / count 压紧（每一轮里的先后不变），整张还是 1 万条时那几年。
 *  压测的都不在废纸篓里（压的是长列表；废纸篓用原型那 28 条试），第几条就是列表里第几行 */
export function manyItems(given: readonly WireItem[], count: number): WireItem[] {
  const base = given.map(({ trashed: _, ...item }) => item);
  const first = base[0];
  const lastOne = base.at(-1);
  if (!first || !lastOne) return [];
  const span = Date.parse(first.saved_at) - Date.parse(lastOne.saved_at) + DAY;
  const top = Math.max(...base.map((item) => item.id));
  const squeeze = Math.min(1, DENSE_FROM / count);
  const newest = Date.parse(first.saved_at);
  const back = (at: string, round: number) => new Date(newest - (newest - Date.parse(at) + round * span) * squeeze).toISOString();
  const out: WireItem[] = [];
  for (let round = 0; out.length < count; round++) {
    for (const item of base) {
      if (out.length >= count) break;
      if (round === 0) {
        out.push(squeeze === 1 ? item : { ...item, saved_at: back(item.saved_at, 0) });
        continue;
      }
      const id = round * top + item.id;
      out.push({ ...item, id, url: `https://x.com/${item.author_handle}/status/${id}`, saved_at: back(item.saved_at, round), published_at: back(item.published_at, round) });
    }
  }
  return out;
}
