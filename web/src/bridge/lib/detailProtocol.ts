// 一条收藏的详情（第 1 段第 10 张工单，后台的 ItemDetail）：打开一条时要，后台照原始数据现算。
// 格式和样例对着（app/Tests/Samples/WindowMessages.json 的 detail），读不懂整条算读不懂，不半截显示。
// 后台的空值不写字段，这里读成 null。
import { parseDetailBackup, type DetailBackup } from './detailBackup';
import { parsePictureWords, type PictureWords } from './pictureWords';
import { isFields, isInteger, parseStats, parseTime, type Stats } from './protocol';
import { parseTranscript, type Transcript } from './transcribeProtocol';
import { parseTranslationProgress, type TranslationProgress } from './translationProgress';

export const DETAIL_PATH = '/v1/items/detail';
/** 视频另下一档（媒体下载第 03 张，后台的 VideoAPI）：正文是收藏编号、视频/ 里的文件名、要几 p；回这个视频现在的样子（parseVideo） */
export const VIDEO_PATH = '/v1/items/video';
export const videoBody = (id: number, file: string, lines: number) => ({ id, file, lines });

export interface Detail {
  id: number;
  source: string;
  url: string;
  savedAt: Date;
  /** 内容.md 的完整路径（「给 AI」那一行写着，第 17 张工单） */
  file: string;
  /** 第一条 */
  root: Post;
  /** 推文串里第一条之后的那些，按发布先后 */
  thread: Post[];
  /** 最外层的评论按先后，每条下面挂着回它的 */
  comments: Comment[];
  /** 只在备份里的图片、视频（备份整理第 10 张，detailBackup.ts）；没有、读不懂是 null */
  backup: DetailBackup | null;
  /** 正文正在翻、或者翻到一半停下了：翻到几成；没有就没有这一项 */
  progress?: TranslationProgress;
  /** 排着等后台自己翻、正轮到它，或者后台没翻成；别的没有这一项 */
  auto?: AutoTranslation;
  /** 几条一起在翻的评论里，还没翻好的那几条的编号；没在翻没有这一项 */
  translating?: string[];
}

/** 后台自己翻这一条（待定第 274 张）：running 从正文翻到最后一组评论都是 */
export interface AutoTranslation {
  phase: 'waiting' | 'running' | 'failed';
  /** 没翻成是为什么 */
  problem: string | null;
}

export interface Post {
  /** 平台上的编号 */
  id: string;
  url: string;
  authorHandle: string;
  authorName: string;
  /** 窗口能读的头像地址；还没下好是 null */
  avatar: string | null;
  text: string;
  publishedAt: Date | null;
  stats: Stats | null;
  media: DetailMedium[];
  /** 引用的那条 */
  quote: Post | null;
  /** X 的长文：有它时正文在这里，text 通常只是推文里那个链接 */
  article: Article | null;
  /** 外文、有字：正文下面出「翻译」（第 23 张工单，后台照 X 的语言标记判断）；中文和没字的没有这一项 */
  translatable?: true;
  /** 翻过了：存着的中文（translateProtocol.ts）；打开就显示它，「显示原文」只在这次看时切回去 */
  translation?: Translation;
  /** Reddit 帖子才有（Reddit这条线第 02 张）：版块、帖子标签、赞同比例、链接帖指向的网址 */
  reddit?: RedditFacts;
}

/** Reddit 帖子那几样（app/Sources/Shared/ItemDetail+Reddit.swift） */
export interface RedditFacts {
  /** r/版块（个人主页上发的是 u/名字） */
  board: string;
  flair: string | null;
  /** 0～1；页面没写是 null */
  upvoteRatio: number | null;
  /** 链接帖（分享外面网页的）指向哪；转帖是原帖的地址 */
  link: string | null;
  /** 转帖（Reddit这条线第 07 张）：原帖在哪个版块，详情里那一行写「转自 r/版块」；不是转帖是 null */
  crosspost: string | null;
}

/** 一条推文的中文：text 对着正文；长文的标题和每一段对着 article.blocks 的下标，没翻的段（图、代码、分隔线）是 null */
export interface Translation {
  text: string;
  article: { title: string; blocks: (string | null)[] } | null;
  /** 还没翻完：没翻到的段是原文或 null */
  partial?: true;
}

export interface Comment {
  post: Post;
  /** 第一条的作者自己写的（「作者补充」） */
  byAuthor: boolean;
  replies: Comment[];
  /** Reddit：页面上没展开、没存下的回复还有几条（存的时候页面上就没展开）；没有就不写 */
  more?: number;
}

export interface DetailMedium {
  kind: 'image' | 'clip' | 'video';
  /** 原图多大（不知道是 0） */
  width: number;
  height: number;
  /** 窗口能读的地址（视频是封面）：存好了是本机的，不下载的是原网站的；没下好、没下成、拿不到是 null */
  src: string | null;
  /** done 存好了、pending 在下、failed 没下成（会再试）；remote 不下载、从原网站看（媒体下载第 01 张），gone 原网站已经拿不到了 */
  state: 'done' | 'pending' | 'failed' | 'remote' | 'gone';
  /** 没下成的原因 */
  error: string | null;
  /** 视频：去 X 上看的地址 */
  link: string | null;
  /** 视频本身（媒体下载第 03 张；外面的 src、state 是它的封面）：X 给了各档地址的才有，以前存的、别的来源没有 */
  video: DetailVideo | null;
  /** 图片/ 里的文件名（视频是封面的；搜索第 07 张：点开搜索结果时照它找到命中的那张）；没有是 null */
  file: string | null;
  /** 图里认出来的字（图片识别）；没认过的没有这一项 */
  words?: PictureWords;
}

/** 一个视频：src 能放（存好了是本机的，没下的是原网站那一档的，原网站拿不到了是 null），state 和图片的一样 */
export interface DetailVideo {
  /** 视频/ 里的文件名：另下一档时说是哪一个 */
  file: string;
  src: string | null;
  state: DetailMedium['state'];
  error: string | null;
  /** 现在这份是几 p（竖着的按短边） */
  lines: number;
  /** X 给的各档，从小到大；bytes 按时长和码率估的大小，估不出是 null */
  qualities: VideoQuality[];
  /** 转文字转到哪了（视频转文字第 01 张）；没转过是 null */
  transcript: Transcript | null;
  /** 这一条里不止一个视频时是第几个（后台照 内容.md 里的先后数，和「视频文字」一节标的一样）；只有一个是 null */
  number: number | null;
}

export interface VideoQuality {
  lines: number;
  width: number;
  height: number;
  bytes: number | null;
  /** 在线放这一档的地址（原网站的，换清晰度用）；没有是 null */
  src: string | null;
}

export interface Article {
  title: string;
  cover: DetailMedium | null;
  blocks: Block[];
}

export type Block =
  | { kind: 'paragraph' | 'bullet' | 'numbered' | 'quote' | 'code' | 'markdown'; text: string }
  | { kind: 'heading'; text: string; level: number }
  | { kind: 'media'; medium: DetailMedium }
  | { kind: 'tweet'; url: string }
  | { kind: 'divider' };

const text = (value: unknown): value is string => typeof value === 'string';
const optional = <T>(value: unknown, parse: (raw: unknown) => T | null): T | null | undefined =>
  value === undefined || value === null ? null : (parse(value) ?? undefined);

export function parseDetail(body: unknown): Detail | null {
  if (!isFields(body) || !isInteger(body.id) || !text(body.source) || !text(body.url)) return null;
  const savedAt = parseTime(body.saved_at);
  const root = parsePost(body.root);
  const thread = list(body.thread, parsePost);
  const comments = list(body.comments, parseComment);
  if (!savedAt || !root || !thread || !comments || !text(body.file)) return null;
  const backup = body.backup === undefined ? null : parseDetailBackup(body.backup);
  const progress = parseTranslationProgress(body.progress);
  const auto = parseAutoTranslation(body.auto);
  const translating = list(body.translating, (raw) => (text(raw) ? raw : null));
  return {
    id: body.id, source: body.source, url: body.url, savedAt, file: body.file, root, thread, comments, backup,
    ...(progress && { progress }), ...(auto && { auto }), ...(translating?.length && { translating }),
  };
}

const PHASES = ['waiting', 'running', 'failed'] as const;

/** 没有、读不懂都是 null（只少一句「等待翻译」，不让整条详情读不出来） */
function parseAutoTranslation(raw: unknown): AutoTranslation | null {
  const phase = isFields(raw) && PHASES.find((one) => one === raw.phase);
  return phase ? { phase, problem: isFields(raw) && text(raw.problem) && raw.problem ? raw.problem : null } : null;
}

function list<T>(value: unknown, parse: (raw: unknown) => T | null): T[] | null {
  if (!Array.isArray(value)) return null;
  const out: T[] = [];
  for (const raw of value) {
    const one = parse(raw);
    if (one === null) return null;
    out.push(one);
  }
  return out;
}

function parsePost(raw: unknown): Post | null {
  if (!isFields(raw) || !text(raw.id) || !text(raw.url) || !text(raw.author_handle) || !text(raw.author_name) || !text(raw.text)) return null;
  const avatar = raw.avatar === undefined ? null : raw.avatar;
  const publishedAt = raw.published_at === undefined ? null : parseTime(raw.published_at);
  const stats = raw.stats === undefined ? null : parseStats(raw.stats);
  const media = list(raw.media, parseMedium);
  const quotes = raw.quote === undefined ? [] : list(raw.quote, parsePost);
  const article = optional(raw.article, parseArticle);
  const translation = optional(raw.translation, parseTranslation);
  const reddit = optional(raw.reddit, parseReddit);
  if (reddit === undefined) return null;
  if ((avatar !== null && !text(avatar)) || (raw.published_at !== undefined && !publishedAt) || stats === undefined) return null;
  if (!media || !quotes || quotes.length > 1 || article === undefined || translation === undefined) return null;
  if (raw.translatable !== undefined && raw.translatable !== true) return null;
  return {
    id: raw.id,
    url: raw.url,
    authorHandle: raw.author_handle,
    authorName: raw.author_name || raw.author_handle,
    avatar,
    text: raw.text,
    publishedAt,
    stats,
    media,
    quote: quotes[0] ?? null,
    article,
    ...(raw.translatable === true ? { translatable: true as const } : {}),
    ...(translation ? { translation } : {}),
    ...(reddit ? { reddit } : {}),
  };
}

function parseReddit(raw: unknown): RedditFacts | null {
  if (!isFields(raw) || !text(raw.board)) return null;
  const flair = raw.flair ?? null;
  const ratio = raw.upvote_ratio ?? null;
  const link = raw.link ?? null;
  const crosspost = raw.crosspost ?? null;
  if ((flair !== null && !text(flair)) || (link !== null && !text(link)) || (crosspost !== null && !text(crosspost))) return null;
  if (ratio !== null && !(typeof ratio === 'number' && ratio >= 0 && ratio <= 1)) return null;
  return { board: raw.board, flair, upvoteRatio: ratio, link, crosspost };
}

function parseTranslation(raw: unknown): Translation | null {
  if (!isFields(raw) || !text(raw.text)) return null;
  const partial = raw.partial === true ? { partial: true as const } : {};
  if (raw.article === undefined || raw.article === null) return { text: raw.text, article: null, ...partial };
  const article = raw.article;
  if (!isFields(article) || !text(article.title) || !Array.isArray(article.blocks)) return null;
  if (!article.blocks.every((one) => one === null || text(one))) return null;
  return { text: raw.text, article: { title: article.title, blocks: article.blocks as (string | null)[] }, ...partial };
}

function parseComment(raw: unknown): Comment | null {
  if (!isFields(raw) || typeof raw.by_author !== 'boolean') return null;
  const post = parsePost(raw.post);
  const replies = list(raw.replies, parseComment);
  const more = raw.more ?? 0;
  if (!isSize(more)) return null;
  return post && replies ? { post, byAuthor: raw.by_author, replies, ...(more > 0 ? { more } : {}) } : null;
}

const KINDS = ['image', 'clip', 'video'] as const;
const STATES = ['done', 'pending', 'failed', 'remote', 'gone'] as const;
const isSize = (value: unknown): value is number => isInteger(value) && value >= 0;

function parseMedium(raw: unknown): DetailMedium | null {
  if (!isFields(raw) || !isSize(raw.width) || !isSize(raw.height)) return null;
  const kind = KINDS.find((one) => one === raw.kind);
  const state = STATES.find((one) => one === raw.state);
  const src = raw.src ?? null;
  const error = raw.error ?? null;
  const link = raw.link ?? null;
  const video = optional(raw.video, parseVideo);
  const file = raw.file ?? null;
  if (!kind || !state || (src !== null && !text(src)) || (error !== null && !text(error)) || (link !== null && !text(link)) || (file !== null && !text(file))) return null;
  const words = parsePictureWords(raw.words);
  return video === undefined ? null : { kind, width: raw.width, height: raw.height, src, state, error, link, video, file, ...(words && { words }) };
}

export function parseVideo(raw: unknown): DetailVideo | null {
  if (!isFields(raw) || !text(raw.file) || !isSize(raw.lines)) return null;
  const state = STATES.find((one) => one === raw.state);
  const src = raw.src ?? null;
  const error = raw.error ?? null;
  const qualities = list(raw.qualities, parseQuality);
  const transcript = optional(raw.transcript, parseTranscript);
  const number = raw.number ?? null;
  if (!state || (src !== null && !text(src)) || (error !== null && !text(error)) || !qualities || transcript === undefined) return null;
  if (number !== null && !(isSize(number) && number > 0)) return null;
  return { file: raw.file, src, state, error, lines: raw.lines, qualities, transcript, number };
}

function parseQuality(raw: unknown): VideoQuality | null {
  if (!isFields(raw) || !isSize(raw.lines) || !isSize(raw.width) || !isSize(raw.height)) return null;
  const bytes = raw.bytes ?? null;
  const src = raw.src ?? null;
  if ((bytes !== null && !isSize(bytes)) || (src !== null && !text(src))) return null;
  return { lines: raw.lines, width: raw.width, height: raw.height, bytes, src };
}

function parseArticle(raw: unknown): Article | null {
  if (!isFields(raw) || !text(raw.title)) return null;
  const cover = optional(raw.cover, parseMedium);
  const blocks = list(raw.blocks, parseBlock);
  return cover === undefined || !blocks ? null : { title: raw.title, cover, blocks };
}

const TEXT_BLOCKS = ['paragraph', 'bullet', 'numbered', 'quote', 'code', 'markdown'] as const;

function parseBlock(raw: unknown): Block | null {
  if (!isFields(raw)) return null;
  const textKind = TEXT_BLOCKS.find((one) => one === raw.kind);
  if (textKind) return text(raw.text) ? { kind: textKind, text: raw.text } : null;
  switch (raw.kind) {
    case 'heading':
      return text(raw.text) && isInteger(raw.level) && raw.level >= 1 ? { kind: 'heading', text: raw.text, level: raw.level } : null;
    case 'media': {
      const medium = parseMedium(raw.medium);
      return medium ? { kind: 'media', medium } : null;
    }
    case 'tweet':
      return text(raw.url) ? { kind: 'tweet', url: raw.url } : null;
    case 'divider':
      return { kind: 'divider' };
    default:
      return null;
  }
}
