// 设置「统计」（统计页第 01 张，待定第 34 张）：照后台的 app/Sources/Shared/StatsAPI.swift 写；样例在 app/Tests/Samples/WindowMessages.json 的 stats、requestStats。
// 只读：收了多少——各时间段、各来源、最近 30 天、整理、收藏最多的作者，各种媒体下好了几个（第 02 张），AI 处理做好了几个（第 03 张），
// 后台这次开了多久、最近 30 天自动重启过几次（第 05 张；插件、备份那两行照「收集」「备份」两页要的）；知识库有多少、向 AI 提问花了多少（知识库第 08 张）。
// 都不算废纸篓里的（「整理」里废纸篓那一格除外）；媒体各占多少不在这里，在「已用空间」（Storage.media）。
// 有一处读不懂就整个算读不懂（页上说没读到，不画一半对一半错的数）。
import { parseAuthor, type Author } from './authorProtocol';
import { isFields, parseTime } from './protocol';
import { STORAGE_MEDIA, type StorageMedia } from './settingsProtocol';
import type { Result } from './shell';

export const STATS_PATH = '/v1/stats';
/** 最近几天：一天一根柱子（和后台的 StatsAPI.days 一样） */
export const STATS_DAYS = 30;

/** 今天、本周（周一起）、本月、今年、全部各几条 */
export interface Periods {
  today: number;
  week: number;
  month: number;
  year: number;
  all: number;
}

export interface LibraryStats {
  saved: Periods;
  /** 最近 30 天每天几条，从早到晚，最后一个是今天 */
  days: number[];
  /** 收着东西的来源，后台不排顺序（页上照来源名单排） */
  sources: { source: string; saved: Periods }[];
  tidy: { unread: number; starred: number; unsorted: number; trashed: number; categories: number; authors: number };
  /** 收藏最多的几位，多的在前 */
  topAuthors: { source: string; author: Author }[];
  /** 旧后台（统计页第 01 张那一版）不写：null，页上媒体的个数写「—」 */
  media: StatsMedia | null;
  /** 旧后台（第 01、02 张那一版）不写：null，页上 AI 处理写「—」 */
  ai: StatsAI | null;
  /** 一次都没拆过不写：null，页上没有这一组 */
  knowledge: StatsKnowledge | null;
  /** 旧后台（第 01～04 张那一版）不写：null，页上后台那一行写「—」 */
  service: StatsService | null;
}

/** 「后台与备份」的后台那一行：这次什么时候开起来的；最近 30 天（和柱子同一段）卡住了自己重启过几次 */
export interface StatsService {
  startedAt: Date;
  restarts: number;
}

/** 「AI 处理」：视频文字转好几个、合起来几秒、排着几个、没转成几个；有校对稿几个；翻过几条；语义搜索开着时建好几条、还差几条（没开是 null） */
export interface StatsAI {
  transcribed: number;
  seconds: number;
  waiting: number;
  failed: number;
  proofread: number;
  translated: number;
  semantic: { indexed: number; remaining: number } | null;
}

/**
 * 「知识库」：几个主题、分在几个主干下；几个条目、从几条收藏里拆出来的；几项等着归类。
 * 向 AI 提问一共几回、最近 30 天（和柱子同一段）几回，发出去、收回来各多少字；接口报了多少钱（美元），一回都没报过是 null
 */
export interface StatsKnowledge {
  topics: number;
  trunks: number;
  entries: number;
  items: number;
  waiting: number;
  asks: number;
  recentAsks: number;
  sent: number;
  got: number;
  cost: number | null;
}

/** 「媒体」：图片、动图、视频、头像照 STORAGE_MEDIA 的顺序各一个；本月下载的视频几个 */
export interface StatsMedia {
  kinds: { name: StorageMedia; stored: number; remote: number; failed: number }[];
  videosThisMonth: number;
}

export interface StatsApi {
  read(): Promise<Result<LibraryStats>>;
}

const isCount = (value: unknown): value is number => typeof value === 'number' && Number.isInteger(value) && value >= 0;

function parsePeriods(raw: unknown): Periods | null {
  if (!isFields(raw)) return null;
  const { today, week, month, year, all } = raw;
  return isCount(today) && isCount(week) && isCount(month) && isCount(year) && isCount(all) ? { today, week, month, year, all } : null;
}

export function parseLibraryStats(body: unknown): LibraryStats | null {
  if (!isFields(body) || !isFields(body.tidy)) return null;
  const saved = parsePeriods(body.saved);
  const days = body.days;
  if (!saved || !Array.isArray(days) || days.length !== STATS_DAYS || !days.every(isCount)) return null;
  const sources: LibraryStats['sources'] = [];
  for (const raw of Array.isArray(body.sources) ? body.sources : [null]) {
    const counts = isFields(raw) ? parsePeriods(raw.saved) : null;
    if (!isFields(raw) || typeof raw.source !== 'string' || !counts) return null;
    sources.push({ source: raw.source, saved: counts });
  }
  const { unread, starred, unsorted, trashed, categories, authors } = body.tidy;
  if (![unread, starred, unsorted, trashed, categories, authors].every(isCount)) return null;
  const topAuthors: LibraryStats['topAuthors'] = [];
  for (const raw of Array.isArray(body.top_authors) ? body.top_authors : [null]) {
    const author = isFields(raw) ? parseAuthor(raw.author) : null;
    if (!isFields(raw) || typeof raw.source !== 'string' || !author) return null;
    topAuthors.push({ source: raw.source, author });
  }
  const tidy = { unread, starred, unsorted, trashed, categories, authors } as LibraryStats['tidy'];
  const media = body.media === undefined ? null : parseMedia(body.media);
  const ai = body.ai === undefined ? null : parseAI(body.ai);
  const knowledge = body.knowledge === undefined ? null : parseKnowledge(body.knowledge);
  const service = body.service === undefined ? null : parseService(body.service);
  if ((body.media !== undefined && !media) || (body.ai !== undefined && !ai)) return null;
  if ((body.knowledge !== undefined && !knowledge) || (body.service !== undefined && !service)) return null;
  return { saved, days: days as number[], sources, tidy, topAuthors, media, ai, knowledge, service };
}

function parseService(raw: unknown): StatsService | null {
  const startedAt = isFields(raw) ? parseTime(raw.started_at) : null;
  return isFields(raw) && startedAt && isCount(raw.restarts) ? { startedAt, restarts: raw.restarts } : null;
}

/** 语义搜索没开时不写 semantic */
function parseAI(raw: unknown): StatsAI | null {
  if (!isFields(raw)) return null;
  const { transcribed, seconds, waiting, failed, proofread, translated, semantic } = raw;
  if (![transcribed, seconds, waiting, failed, proofread, translated].every(isCount)) return null;
  const counts = { transcribed, seconds, waiting, failed, proofread, translated } as Omit<StatsAI, 'semantic'>;
  if (semantic === undefined) return { ...counts, semantic: null };
  if (!isFields(semantic) || !isCount(semantic.indexed) || !isCount(semantic.remaining)) return null;
  return { ...counts, semantic: { indexed: semantic.indexed, remaining: semantic.remaining } };
}

/** 接口都没报过花了多少时不写 cost */
function parseKnowledge(raw: unknown): StatsKnowledge | null {
  if (!isFields(raw)) return null;
  const { topics, trunks, entries, items, waiting, asks, recent_asks: recentAsks, sent, got, cost } = raw;
  const counts = { topics, trunks, entries, items, waiting, asks, recentAsks, sent, got } as Omit<StatsKnowledge, 'cost'>;
  if (!Object.values(counts).every(isCount)) return null;
  if (cost === undefined) return { ...counts, cost: null };
  return typeof cost === 'number' && cost >= 0 ? { ...counts, cost } : null;
}

/** 四种照顺序、一种不少 */
function parseMedia(raw: unknown): StatsMedia | null {
  if (!isFields(raw) || !isCount(raw.videos_this_month) || !Array.isArray(raw.kinds) || raw.kinds.length !== STORAGE_MEDIA.length) return null;
  const kinds: StatsMedia['kinds'] = [];
  for (const [index, name] of STORAGE_MEDIA.entries()) {
    const one: unknown = raw.kinds[index];
    if (!isFields(one) || one.name !== name || !isCount(one.stored) || !isCount(one.remote) || !isCount(one.failed)) return null;
    kinds.push({ name, stored: one.stored, remote: one.remote, failed: one.failed });
  }
  return { kinds, videosThisMonth: raw.videos_this_month };
}

export function statsApi(shell: {
  get<T>(path: string, params: (string | null)[], parse: (body: unknown) => T | null, what: string): Promise<Result<T>>;
}): StatsApi {
  return { read: () => shell.get(STATS_PATH, [], parseLibraryStats, '统计') };
}
