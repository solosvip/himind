// 设置页用的几条路和回话的格式（第 1 段第 21 张工单），照后台的 app/Sources/Shared/SettingsAPI.swift 写；样例在 app/Tests/Samples/WindowMessages.json。
// 字段名在线上用下划线、时间是 ISO 8601（和列表一样）；读进来换成网页这边的写法。有一处读不懂就整个算读不懂。
import { parseAutomatic, type Automatic } from './automatic';
import { isCount, isFields, isInteger, parseTime } from './protocol';

export const SETTINGS_PATH = '/v1/settings';
export const LIBRARY_PATH = '/v1/library';
export const STORAGE_PATH = '/v1/library/storage';
export const DOWNLOADS_PATH = '/v1/downloads';
export const RETRY_PATH = '/v1/downloads/retry';
export const PLUGIN_PATH = '/v1/plugin';

export interface Settings {
  /** 图片清晰度（真实质量），只影响以后新存的图 */
  imageQuality: number;
  /** 滑块的两头 */
  imageQualityMin: number;
  imageQualityMax: number;
  /** 每档存出来约是原图的几分之几（0～1），从 imageQualityMin 排到 imageQualityMax */
  imageRatios: number[];
  /** 窗口铺的纸（第 37 张工单）：paper 模块那份名单里的名字；后台只照原样记，名单里没有的由 paper 模块当成默认的纸 */
  paper: string;
  /** 调过的纸各调到多少（0～100）；没调过的不在里面 */
  paperAlpha: Record<string, number>;
  /** 收藏里的图片和视频下不下（媒体下载第 01 张） */
  mediaDownload: MediaDownload;
  /** 勾选名单：按这个顺序列，两样都不能下的列着、勾不了 */
  mediaSources: MediaSource[];
  /** 设置里露不露「高级」那一页（待定第 37 张）；旧后台不写算藏着 */
  advanced: boolean;
  /** 改过的快捷键（待定第 40 张）：操作 → 键，没有快捷键的是空字；后台只照原样记，读不懂的由 shortcuts 模块当没改过。旧后台不写算没改过 */
  shortcuts: Record<string, string>;
  /** 导出放哪（下载与导出）：每次询问；导出到的文件夹，空字是「下载」（每次询问时是上回选的，面板从它打开）。旧后台不写算导出到「下载」、不问 */
  exportAsk: boolean;
  exportFolder: string;
  /** 公众号列表怎么排（2026-12-05 用户看过小样，设置「外观」里选）：rows 不放封面，cards 封面占满一栏。旧后台不写算不放封面 */
  wechatLook: WechatLook;
  /** 公众号自动保存（公众号这条线第 05 张，设置「收集」页）：开着时插件在 Chrome 里一打开公众号文章就存。旧后台不写算关 */
  wechatAutoSave: boolean;
  /** 收件箱里的推文自动保存（公众号这条线第 17 张，设置「收集」页）：开着时从收件箱在 Chrome 里打开的推文一打开就存。旧后台不写算关 */
  inboxTweetAutoSave: boolean;
  /** 小红书自动保存（小红书这条线第 04 张，设置「收集」页）：开着时插件在 Chrome 里一点开小红书笔记就存。旧后台不写算关 */
  xhsAutoSave: boolean;
  /** 抖音自动保存（抖音这条线第 04 张，设置「收集」页）：开着时插件在 Chrome 里一点开抖音视频就存，推荐页刷到的每一条都存。旧后台不写算关 */
  douyinAutoSave: boolean;
  /** Reddit 自动保存（Reddit这条线第 05 张）：开着时一打开 Reddit 帖子就存，列表里刷过的不存。旧后台不写算关 */
  redditAutoSave: boolean;
  /** YouTube 自动保存（YouTube这条线第 06 张）：开着时一打开 YouTube 视频就存，Shorts 刷到的每一条都存。旧后台不写算关 */
  youtubeAutoSave: boolean;
  /** 哔哩哔哩自动保存（哔哩哔哩这条线第 10 张）：开着时一打开视频、动态、专栏就存，自动连播到的也存，封面上路过的不存。旧后台不写算关 */
  biliAutoSave: boolean;
  /** Instagram 自动保存（Instagram这条线第 06 张）：开着时一点开帖子、短视频刷到一条就存。旧后台不写算关 */
  insAutoSave: boolean;
  /** 普通网页右下角的小圆钮出不出现（网页这条线第 04 张）；webDotHidden 是在网页上右键关掉了的网站（域名），后关的在前。旧后台不写算出现、没关过 */
  webDot: boolean;
  webDotHidden: string[];
  /** 图片照画面自动归类（图片页第 02 张），默认开着；没开语义搜索时不归 */
  photoFiling: boolean;
  /** 自动做的几样各开着没有（待定第 302 张） */
  automatic: Record<Automatic, boolean>;
}

export type WechatLook = 'rows' | 'cards';

/** 挑了哪些来源的图片、哪些来源的视频（来源编号，如 'x'）；动图、文章插图、视频封面跟着图片 */
export interface MediaChoice {
  images: string[];
  videos: string[];
}

/** 下不下：总开关，加勾着的（图片、视频分开勾，待定第 59 张）。真正下载要总开关开着、勾着这一样、这个来源能下这一样 */
export interface MediaDownload extends MediaChoice {
  enabled: boolean;
}

/** 一个来源能下什么（名字、图标在来源名单里）；online：视频不下、在 himind 里在线放（YouTube，YouTube这条线第 05 张），后台没写是 false */
export interface MediaSource {
  id: string;
  images: boolean;
  videos: boolean;
  online?: boolean;
}

/** 改设置时写的几项；不改的不写。paperAlpha 只写这回调了的纸，后台和记着的合在一起；mediaDownload 整个换掉 */
export interface SettingsChange {
  imageQuality?: number;
  paper?: string;
  paperAlpha?: Record<string, number>;
  mediaDownload?: MediaDownload;
  advanced?: boolean;
  /** 整个换掉 */
  shortcuts?: Readonly<Record<string, string>>;
  exportAsk?: boolean;
  /** 完整路径，空字是「下载」 */
  exportFolder?: string;
  wechatLook?: WechatLook;
  wechatAutoSave?: boolean;
  inboxTweetAutoSave?: boolean;
  xhsAutoSave?: boolean;
  douyinAutoSave?: boolean;
  redditAutoSave?: boolean;
  youtubeAutoSave?: boolean;
  biliAutoSave?: boolean;
  insAutoSave?: boolean;
  webDot?: boolean;
  /** 要恢复小圆钮的那一个网站（域名） */
  webDotRestore?: string;
  photoFiling?: boolean;
  /** 只写要改的那几个 */
  automatic?: Partial<Record<Automatic, boolean>>;
}

/** 纸的名字的写法（和后台 SettingsAPI.isPaperName 一样）：小写字母、数字、连字符，1～32 个 */
export const isPaperName = (name: unknown): name is string => typeof name === 'string' && /^[a-z0-9-]{1,32}$/.test(name);
const isAlpha = (value: unknown): value is number => isInteger(value) && value >= 0 && value <= 100;

/** 资料库最外层的几部分（后台的 Storage.parts 的 name） */
export type StoragePart = 'items' | 'database' | 'cache' | 'models' | 'runtimes' | 'other';
const STORAGE_PARTS: readonly StoragePart[] = ['items', 'database', 'cache', 'models', 'runtimes', 'other'];
/** 收藏里的媒体分开数的几种（后台的 Storage.media，统计页第 02 张）：图片（含文章插图、视频封面）、动图、视频、头像，照这个顺序 */
export const STORAGE_MEDIA = ['image', 'clip', 'video', 'avatar'] as const;
export type StorageMedia = (typeof STORAGE_MEDIA)[number];

export interface Storage {
  parts: { name: StoragePart; bytes: number }[];
  /** 收藏里的媒体各占多少（算在 items 里面）；升级前数的那一份没分开数，是空的；旧后台不写也算空的 */
  media: { name: StorageMedia; bytes: number }[];
  /** 语义搜索索引占多少（算在 database 里面，统计页第 04 张）；升级前数的那一份、旧后台没单独数是 null */
  semanticIndex: number | null;
  /** 资料库所在的那块盘还剩多少（每回要时现读）；读不出来、旧后台不写是 null */
  free: number | null;
  total: number;
  /** 什么时候数的；一回都没数过是 null（这时 parts 是空的，第 1 段第 46 张） */
  measuredAt: Date | null;
  /** 正在重数：给的是上回数的，数完再要就是新的（设置页这时隔一会儿再要一回） */
  measuring: boolean;
}

export interface Downloads {
  /** 没下成的一共几张 */
  failed: number;
  /** 各是什么原因、各几张，张数多的在前 */
  reasons: { reason: string; count: number }[];
  /** 还在排队等下的 */
  waiting: number;
  /** 下载工人正在干活（重试以后，等它停下来才算试完） */
  busy: boolean;
}

export interface PluginStatus {
  /** 插件上次来说话；从没来过是 null */
  seenAt: Date | null;
  /** 插件上次存下一条；从没存过是 null */
  savedAt: Date | null;
  /** Chrome 里的插件是哪一版：插件报到时说的（插件跟着himind走第 02 张）；没报到过（旧插件不报到）是 null */
  version: string | null;
  /** himind 应用里带的那份插件是哪一版；开发时直接跑的后台不说，是 null */
  bundled: string | null;
  /** 插件为了 himind 带的新版重新加载过、读到的还是旧的：不是从 himind 的插件文件夹装的（第 03 张） */
  stuck: boolean;
}

export function parseSettings(body: unknown): Settings | null {
  if (!isFields(body)) return null;
  const { image_quality: quality, image_quality_min: min, image_quality_max: max, image_ratios: ratios } = body;
  if (!isInteger(quality) || !isInteger(min) || !isInteger(max) || min > max || quality < min || quality > max) return null;
  if (!Array.isArray(ratios) || ratios.length !== max - min + 1 || !ratios.every((r) => typeof r === 'number' && r > 0 && r < 1)) return null;
  const { paper, paper_alpha: alphas } = body;
  if (!isPaperName(paper) || !isFields(alphas)) return null;
  if (!Object.entries(alphas).every(([name, alpha]) => isPaperName(name) && isAlpha(alpha))) return null;
  const mediaDownload = parseMediaDownload(body.media_download);
  const mediaSources = parseMediaSources(body.media_sources);
  if (!mediaDownload || !mediaSources) return null;
  const advanced = body.advanced ?? false;
  if (typeof advanced !== 'boolean') return null;
  const shortcuts = body.shortcuts ?? {};
  if (!isFields(shortcuts) || !Object.values(shortcuts).every((combo) => typeof combo === 'string')) return null;
  const { export_ask: exportAsk = false, export_folder: exportFolder = '' } = body;
  if (typeof exportAsk !== 'boolean' || typeof exportFolder !== 'string' || (exportFolder !== '' && !exportFolder.startsWith('/'))) return null;
  const wechatLook = body.wechat_look ?? 'rows';
  if (wechatLook !== 'rows' && wechatLook !== 'cards') return null;
  const { wechat_auto_save: wechatAutoSave = false, inbox_tweet_auto_save: inboxTweetAutoSave = false, xhs_auto_save: xhsAutoSave = false } = body;
  const { douyin_auto_save: douyinAutoSave = false, reddit_auto_save: redditAutoSave = false, youtube_auto_save: youtubeAutoSave = false } = body;
  const { bili_auto_save: biliAutoSave = false, ins_auto_save: insAutoSave = false } = body;
  const { web_dot: webDot = true, web_dot_hidden: webDotHidden = [], photo_filing: photoFiling = true } = body;
  if (typeof wechatAutoSave !== 'boolean' || typeof inboxTweetAutoSave !== 'boolean' || typeof xhsAutoSave !== 'boolean') return null;
  if (typeof douyinAutoSave !== 'boolean' || typeof redditAutoSave !== 'boolean' || typeof youtubeAutoSave !== 'boolean') return null;
  if (typeof biliAutoSave !== 'boolean' || typeof insAutoSave !== 'boolean') return null;
  const automatic = parseAutomatic(body.automatic);
  if (typeof webDot !== 'boolean' || !isTexts(webDotHidden) || typeof photoFiling !== 'boolean' || !automatic) return null;
  return {
    imageQuality: quality, imageQualityMin: min, imageQualityMax: max, imageRatios: ratios,
    paper, paperAlpha: { ...(alphas as Record<string, number>) }, mediaDownload, mediaSources, advanced, shortcuts: { ...(shortcuts as Record<string, string>) },
    exportAsk, exportFolder, wechatLook, wechatAutoSave, inboxTweetAutoSave, xhsAutoSave, douyinAutoSave, redditAutoSave, youtubeAutoSave,
    biliAutoSave, insAutoSave, webDot, webDotHidden, photoFiling, automatic,
  };
}

const isTexts = (value: unknown): value is string[] => Array.isArray(value) && value.every((one) => typeof one === 'string');

function parseMediaDownload(raw: unknown): MediaDownload | null {
  if (!isFields(raw) || typeof raw.enabled !== 'boolean' || !isTexts(raw.images) || !isTexts(raw.videos)) return null;
  return { enabled: raw.enabled, images: [...raw.images], videos: [...raw.videos] };
}

function parseMediaSources(raw: unknown): MediaSource[] | null {
  if (!Array.isArray(raw)) return null;
  const sources: MediaSource[] = [];
  for (const one of raw) {
    if (!isFields(one) || typeof one.id !== 'string' || typeof one.images !== 'boolean' || typeof one.videos !== 'boolean') return null;
    if (one.online !== undefined && typeof one.online !== 'boolean') return null;
    sources.push({ id: one.id, images: one.images, videos: one.videos, online: one.online === true });
  }
  return sources;
}

/** 改设置的正文：字段名换成线上的写法，没写的项不带 */
export function settingsChangeBody(change: SettingsChange): Record<string, unknown> {
  return {
    ...(change.imageQuality !== undefined && { image_quality: change.imageQuality }),
    ...(change.paper !== undefined && { paper: change.paper }),
    ...(change.paperAlpha !== undefined && { paper_alpha: change.paperAlpha }),
    ...(change.mediaDownload !== undefined && { media_download: { enabled: change.mediaDownload.enabled, images: change.mediaDownload.images, videos: change.mediaDownload.videos } }),
    ...(change.advanced !== undefined && { advanced: change.advanced }),
    ...(change.shortcuts !== undefined && { shortcuts: change.shortcuts }),
    ...(change.exportAsk !== undefined && { export_ask: change.exportAsk }),
    ...(change.exportFolder !== undefined && { export_folder: change.exportFolder }),
    ...(change.wechatLook !== undefined && { wechat_look: change.wechatLook }),
    ...(change.wechatAutoSave !== undefined && { wechat_auto_save: change.wechatAutoSave }),
    ...(change.inboxTweetAutoSave !== undefined && { inbox_tweet_auto_save: change.inboxTweetAutoSave }),
    ...(change.xhsAutoSave !== undefined && { xhs_auto_save: change.xhsAutoSave }),
    ...(change.douyinAutoSave !== undefined && { douyin_auto_save: change.douyinAutoSave }),
    ...(change.redditAutoSave !== undefined && { reddit_auto_save: change.redditAutoSave }),
    ...(change.youtubeAutoSave !== undefined && { youtube_auto_save: change.youtubeAutoSave }),
    ...(change.biliAutoSave !== undefined && { bili_auto_save: change.biliAutoSave }),
    ...(change.insAutoSave !== undefined && { ins_auto_save: change.insAutoSave }),
    ...(change.webDot !== undefined && { web_dot: change.webDot }),
    ...(change.webDotRestore !== undefined && { web_dot_restore: change.webDotRestore }),
    ...(change.photoFiling !== undefined && { photo_filing: change.photoFiling }),
    ...(change.automatic !== undefined && { automatic: change.automatic }),
  };
}

export function parseLibrary(body: unknown): { path: string } | null {
  return isFields(body) && typeof body.path === 'string' && body.path ? { path: body.path } : null;
}

export function parseStorage(body: unknown): Storage | null {
  if (!isFields(body) || !isCount(body.total) || !Array.isArray(body.parts) || typeof body.measuring !== 'boolean') return null;
  const measuredAt = body.measured_at === undefined ? null : parseTime(body.measured_at);
  if (body.measured_at !== undefined && !measuredAt) return null;
  const parts: Storage['parts'] = [];
  for (const raw of body.parts) {
    const name = isFields(raw) ? STORAGE_PARTS.find((known) => known === raw.name) : undefined;
    if (!name || !isFields(raw) || !isCount(raw.bytes)) return null;
    parts.push({ name, bytes: raw.bytes });
  }
  const media: Storage['media'] = [];
  const listed = body.media === undefined ? [] : Array.isArray(body.media) ? body.media : [null];
  for (const raw of listed) {
    const name = isFields(raw) ? STORAGE_MEDIA.find((known) => known === raw.name) : undefined;
    if (!name || !isFields(raw) || !isCount(raw.bytes)) return null;
    media.push({ name, bytes: raw.bytes });
  }
  // 这两样后来才有：不写是 null，写了就得是个大小（统计页第 04 张）
  const semanticIndex = body.semantic_index === undefined ? null : body.semantic_index;
  const free = body.free === undefined ? null : body.free;
  if ((semanticIndex !== null && !isCount(semanticIndex)) || (free !== null && !isCount(free))) return null;
  return { parts, media, semanticIndex, free, total: body.total, measuredAt, measuring: body.measuring };
}

export function parseDownloads(body: unknown): Downloads | null {
  if (!isFields(body) || !isCount(body.failed) || !isCount(body.waiting) || typeof body.busy !== 'boolean' || !Array.isArray(body.reasons)) return null;
  const reasons: Downloads['reasons'] = [];
  for (const raw of body.reasons) {
    if (!isFields(raw) || typeof raw.reason !== 'string' || !isCount(raw.count)) return null;
    reasons.push({ reason: raw.reason, count: raw.count });
  }
  return { failed: body.failed, reasons, waiting: body.waiting, busy: body.busy };
}

export function parsePlugin(body: unknown): PluginStatus | null {
  if (!isFields(body)) return null;
  const time = (value: unknown) => (value === undefined || value === null ? null : (parseTime(value) ?? undefined));
  const seenAt = time(body.seen_at);
  const savedAt = time(body.saved_at);
  const text = (value: unknown) => (value === undefined || value === null ? null : typeof value === 'string' && value ? value : undefined);
  const version = text(body.version);
  const bundled = text(body.bundled);
  const stuck = body.stuck === undefined || body.stuck === null ? false : typeof body.stuck === 'boolean' ? body.stuck : undefined;
  if (seenAt === undefined || savedAt === undefined || version === undefined || bundled === undefined || stuck === undefined) return null;
  return { seenAt, savedAt, version, bundled, stuck };
}
