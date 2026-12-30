// 按意思搜（搜索第 05 张，后台的 SemanticAPI：app/Sources/Shared/SemanticAPI.swift，样例在 app/Tests/Samples/WindowMessages.json）：
// 打开了语义搜索时，搜索结果页不按时间排，后台把「意思多像」和「一字不差搜到」合在一起排好一串回来（最多 200 条），网页照这个顺序列。
// preparing：向量服务还没起来（第一次搜要加载模型），这一回没搜；网页写「正在准备语义搜索」，再带 wait 问一回。
// updating：preparing 是因为先要照新的版本单补装库（himind 升级以后头一回用；本地模型统一管理第 02 张），网页写「正在更新语义搜索要用的库」；
// 带 wait 的后台也只等一会儿（外框一个请求等太久算超时），没补完照旧回 preparing、updating，网页接着带 wait 问。
// paused：内存不够、为这一回搜索停下让路的后台活（「转写」，本地模型统一管理第 04 张），网页弹提示条；没谁让路不写。
// near、looked（待定第 260 张）：最像的也说不准是不是，后台照列、写 near，网页在最前面说一声；最像的也不像，一条都不列、写 looked（查过几条），网页写在空状态里。
// 搜图片、视频画面（搜索第 07 张）：what 是 image、video、all 时，hit 多一个 media（画面上最像的是哪张图、视频第几秒）；
// 面板「图片」「视频」后面的数另要一条（SEMANTIC_MEDIA_PATH，范围和搜索一样，不带 q）。
import { isFields, isInteger, onlyTrue, parseItems, type Item } from './protocol';

export const SEMANTIC_PATH = '/v1/items/semantic';
export const SEMANTIC_MEDIA_PATH = '/v1/items/semantic/media';

/** 搜什么：字、图片、视频画面、全部（不写是字） */
export type SemanticWhat = 'text' | 'image' | 'video' | 'all';

/** 为什么搜到它：意思上最像的是正文还是评论里的哪一段（只是一字不差搜到的没有）；exact 是关键词也搜得到；media 是画面上最像的那张 */
export interface SemanticHit {
  id: number;
  part: 'body' | 'comment' | null;
  text: string | null;
  exact: boolean;
  media: SemanticMedia | null;
}

/** 命中的那张图、视频的那一秒 */
export interface SemanticMedia {
  /** video 也包括动图 */
  kind: 'image' | 'video';
  /** 这条收藏里的文件名（2.webp、6.mp4）：详情里照它找到那一张（DetailMedium.file、视频的 video.file） */
  name: string;
  /** 视频的第几秒（那 2 秒的开头）；图片是 null */
  second: number | null;
  /** 评论区里的 */
  comment: boolean;
  /** 列表那一行的第几张就是它（视频是它的封面那张，从 0 数）；行里没有是 null */
  tile: number | null;
  /** 一张小图（视频是封面）：行里没有它、或者一行只放一张图时用；没有是 null */
  thumb: string | null;
}

/** 「搜什么」菜单要的：范围里有几条收藏的图片、视频画面算好了能搜；waiting 是还排着没算完的几条 */
export interface MediaCounts {
  images: number;
  videos: number;
  /** 还排着没算完、本机有下好的图片（视频）的几条：是 0 的那种灰着时，有没算完的说「还在算」，没有才说「没下载」 */
  waitingImages: number;
  waitingVideos: number;
}

const count = (value: unknown): value is number => isInteger(value) && value >= 0;

export function parseMediaCounts(body: unknown): MediaCounts | null {
  if (!isFields(body) || !count(body.images) || !count(body.videos) || !count(body.waiting_images) || !count(body.waiting_videos)) return null;
  return { images: body.images, videos: body.videos, waitingImages: body.waiting_images, waitingVideos: body.waiting_videos };
}

/** 可写可不写的一样：没写、写了 null 是 null；写了读不懂是 undefined */
const nullable = <T>(raw: unknown, fits: (value: unknown) => value is T): T | null | undefined =>
  raw === undefined || raw === null ? null : fits(raw) ? raw : undefined;
const isText = (value: unknown): value is string => typeof value === 'string';
const isLooked = (value: unknown): value is SemanticLooked => isFields(value) && count(value.items) && count(value.left);

/** 没写是 null；写了读不懂是 undefined */
function parseMedia(raw: unknown): SemanticMedia | null | undefined {
  if (raw === undefined || raw === null) return null;
  if (!isFields(raw) || (raw.kind !== 'image' && raw.kind !== 'video') || typeof raw.name !== 'string' || typeof raw.comment !== 'boolean') return undefined;
  const [second, tile, thumb] = [nullable(raw.second, count), nullable(raw.tile, count), nullable(raw.thumb, isText)];
  if (second === undefined || tile === undefined || thumb === undefined) return undefined;
  return { kind: raw.kind, name: raw.name, second, comment: raw.comment, tile, thumb };
}

/** 一条够得上的都没有时，范围里查过哪些 */
export interface SemanticLooked {
  /** 查过几条 */
  items: number;
  /** 没有字可查的几条：没有文字，或者还没处理完 */
  left: number;
}

export interface SemanticResults {
  preparing: boolean;
  /** 先要补装库（只在 preparing 时有） */
  updating?: true;
  /** 为这一回搜索停下让路的（「转写」）；没谁让路不写 */
  paused?: string;
  /** 最像的也说不准是不是，又没有一字不差搜到的 */
  near?: true;
  /** 一条够得上的都没有（只在 items 空着时有） */
  looked?: SemanticLooked;
  /** 排好的，最像的在前 */
  items: Item[];
  /** 和 items 一条对一条 */
  hits: SemanticHit[];
}

/** 一条读不懂、条数或编号和 items 对不上，整个算读不懂 */
export function parseSemantic(body: unknown): SemanticResults | null {
  if (!isFields(body) || typeof body.preparing !== 'boolean' || !Array.isArray(body.hits)) return null;
  const [updating, near] = [onlyTrue(body, 'updating'), onlyTrue(body, 'near')];
  const [paused, looked] = [nullable(body.paused, isText), nullable(body.looked, isLooked)];
  if (updating === null || near === null || paused === undefined || looked === undefined) return null;
  const items = parseItems(body);
  if (!items || items.length !== body.hits.length) return null;
  const hits: SemanticHit[] = [];
  for (const [index, raw] of body.hits.entries()) {
    if (!isFields(raw) || !isInteger(raw.id) || raw.id !== items[index]?.id || typeof raw.exact !== 'boolean') return null;
    const part = raw.part === undefined || raw.part === null ? null : raw.part === 'body' || raw.part === 'comment' ? raw.part : undefined;
    const text = raw.text === undefined || raw.text === null ? null : typeof raw.text === 'string' ? raw.text : undefined;
    const media = parseMedia(raw.media);
    if (part === undefined || text === undefined || (part === null) !== (text === null) || media === undefined) return null;
    hits.push({ id: raw.id, part, text, exact: raw.exact, media });
  }
  const seen = looked && { looked: { items: looked.items, left: looked.left } };
  return { preparing: body.preparing, ...updating, ...near, ...(paused ? { paused } : {}), ...seen, items, hits };
}
