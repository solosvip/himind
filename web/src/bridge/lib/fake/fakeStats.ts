// 假后台的「统计」（统计页第 01 张）：照后台 app/Sources/Agent/Library/Library+Stats.swift 的算法，从假外框存着的收藏现算。
// 都不算废纸篓里的（「整理」的废纸篓那一格除外）；每周从周一算；作者照作者目录的写法，收藏最多的前 5 位，一样多时最近存过的在前。
// 编造数据都在往年（新原型的收藏是 2026 年 10 月的），拿真的今天算，今天、本周、本月一条都没有：假后台把最新存的那一条的那一刻当成「现在」。
// 媒体（第 02 张）照每条列表里的配图数：有缩略图的算下好了、没有的算只记了地址（假外框不记下载状态，没下成的总是 0）；
// 头像照作者：有头像的算下好了；本月下载的视频是「现在」那个月存的、有缩略图的视频。
// AI 处理（第 03 张）假外框不记视频文字：照检查摆的 FakeStatsAI 回；语义搜索照假的本地模型开没开（下好、开着才写建好几条），
// 建好的是没在废纸篓里的一共几条减去 unindexed。后台开了多久、重启几次（第 05 张）照检查摆的 FakeStatsService 回；
// 知识库（知识库第 08 张）照检查摆的 FakeStatsKnowledge 回，一条都没收过时没有。
import type { Category } from '../categoryProtocol';
import type { WireItem } from '../protocol';
import { STORAGE_MEDIA } from '../settingsProtocol';
import { STATS_DAYS, STATS_PATH } from '../statsProtocol';
import type { FakeReply } from './fakePages';

/** 检查摆的「AI 处理」：unindexed 是还差几条没建索引；semanticOn 照假的本地模型 */
export interface FakeStatsAI {
  transcribed: number;
  seconds: number;
  waiting: number;
  failed: number;
  proofread: number;
  translated: number;
  unindexed: number;
}

export const fakeStatsAI = (): FakeStatsAI => ({ transcribed: 12, seconds: 13_830, waiting: 2, failed: 1, proofread: 9, translated: 41, unindexed: 5 });

/** 检查摆的「后台与备份」后台那一行：什么时候开起来的（照真的现在往前推，页上照真的现在算开了多久）、最近 30 天重启几次 */
export interface FakeStatsService {
  startedAt: string;
  restarts: number;
}

/** 开了 3 天 4 小时 10 分钟、重启过 1 次（小样上那样） */
export const fakeStatsService = (): FakeStatsService => ({ startedAt: new Date(Date.now() - ((3 * 24 + 4) * 60 + 10) * 60_000).toISOString(), restarts: 1 });

/** 检查摆的「知识库」，照后台写的样子：没报过花了多少的不写 cost；null 是一次都没拆过 */
export interface FakeStatsKnowledge {
  topics: number;
  trunks: number;
  entries: number;
  items: number;
  waiting: number;
  asks: number;
  recent_asks: number;
  sent: number;
  got: number;
  cost?: number;
}

export const fakeStatsKnowledge = (): FakeStatsKnowledge => ({
  topics: 57, trunks: 4, entries: 320, items: 86, waiting: 3, asks: 1312, recent_asks: 56, sent: 1_204_000, got: 183_500, cost: 1.234,
});

/** 作者目录里的一位（fakeAuthors 算的那样） */
type AuthorWire = { id: string; count: number; last_saved: string };

const TOP = 5;

export function answerStats(
  items: readonly WireItem[],
  categories: readonly Category[],
  authorsOf: (items: readonly WireItem[], source: string) => AuthorWire[],
  made: { ai: { counts: FakeStatsAI; semanticOn: boolean }; knowledge: FakeStatsKnowledge | null; service: FakeStatsService },
  method: string,
  path: string,
): FakeReply | null {
  if (path !== STATS_PATH) return null;
  if (method !== 'GET') return { status: 405, body: { error: `${path} 不收 ${method}` } };
  const kept = items.filter((item) => !item.trashed);
  const newest = Math.max(...kept.map((item) => Date.parse(item.saved_at)));
  const now = new Date(Number.isFinite(newest) ? newest : Date.now());
  const day = (back: number) => new Date(now.getFullYear(), now.getMonth(), now.getDate() - back).getTime();
  const starts = { today: day(0), week: day((now.getDay() + 6) % 7), month: new Date(now.getFullYear(), now.getMonth(), 1).getTime(),
    year: new Date(now.getFullYear(), 0, 1).getTime() };
  const end = day(-1);
  const periods = (some: readonly WireItem[]) => {
    const times = some.map((item) => Date.parse(item.saved_at)).filter((at) => at < end);
    const since = (start: number) => times.filter((at) => at >= start).length;
    return { today: since(starts.today), week: since(starts.week), month: since(starts.month), year: since(starts.year), all: some.length };
  };
  const sources = [...new Set(kept.map((item) => item.source))].sort();
  const days = Array.from({ length: STATS_DAYS }, (_, index) => {
    const from = day(STATS_DAYS - 1 - index);
    const to = day(STATS_DAYS - 2 - index);
    return kept.filter((item) => Date.parse(item.saved_at) >= from && Date.parse(item.saved_at) < to).length;
  });
  const authors = sources.flatMap((source) => authorsOf(kept, source).map((author) => ({ source, author })));
  const top = [...authors].sort((a, b) => b.author.count - a.author.count || b.author.last_saved.localeCompare(a.author.last_saved)).slice(0, TOP);
  return {
    status: 200,
    body: {
      saved: periods(kept),
      days,
      sources: sources.map((source) => ({ source, saved: periods(kept.filter((item) => item.source === source)) })),
      tidy: {
        unread: kept.filter((item) => !item.read).length,
        starred: kept.filter((item) => item.starred).length,
        unsorted: kept.filter((item) => !(item.categories ?? []).length).length,
        trashed: items.length - kept.length,
        categories: categories.length,
        authors: authors.length,
      },
      top_authors: top,
      media: media(kept, starts.month),
      ai: aiWire(made.ai.counts, made.ai.semanticOn, kept.length),
      ...(made.knowledge && kept.length > 0 && { knowledge: made.knowledge }),
      service: { started_at: made.service.startedAt, restarts: made.service.restarts },
    },
  };
}

function aiWire({ unindexed, ...counts }: FakeStatsAI, semanticOn: boolean, kept: number) {
  const indexed = Math.max(0, kept - unindexed);
  return { ...counts, ...(semanticOn && { semantic: { indexed, remaining: kept - indexed } }) };
}

function media(kept: readonly WireItem[], monthStart: number) {
  const all = kept.flatMap((item) => (item.media ?? []).map((one) => ({ ...one, saved: Date.parse(item.saved_at) })));
  // 一位作者存了几条，哪条带着头像都算他有
  const people = new Map<string, boolean>();
  for (const item of kept.filter((one) => one.author_id)) {
    const key = `${item.source}/${item.author_id}`;
    people.set(key, !!item.avatar || !!people.get(key));
  }
  const kinds = STORAGE_MEDIA.map((name) => {
    if (name === 'avatar') {
      const stored = [...people.values()].filter(Boolean).length;
      return { name, stored, remote: people.size - stored, failed: 0 };
    }
    const some = all.filter((one) => one.kind === name);
    const stored = some.filter((one) => one.thumb).length;
    return { name, stored, remote: some.length - stored, failed: 0 };
  });
  const month = all.filter((one) => one.kind === 'video' && one.thumb && one.saved >= monthStart).length;
  return { kinds, videos_this_month: month };
}
