// 图文的详情（小红书、Instagram，第 1 段第 32 张工单，新原型 图文.js 的 detail）：全部的图（原图，带宽高）、正文、收藏时存下的评论。
// 打开一条时要。列表那一张卡片要的（标题、第一张图、几张、点赞数）跟着列表来（protocol.ts 的 NoteFacts）。
// 后台照这份给公众号的小绿书（公众号这条线第 08 张，没有评论，app/Sources/Shared/NoteAPI.swift）；小红书、抖音图文、哔哩哔哩的动态和专栏也是；
// Instagram 的帖子后台也给了，网页上的按钮还没做。
// 后台的空值不写字段，这里读成 null；读不懂整条算读不懂，不半截显示。
import { parseDetailBackup, type DetailBackup } from './detailBackup';
import { isCount, isFields, isInteger, parseTime } from './protocol';
import { parseTranscript, type Transcript } from './transcribeProtocol';

export const NOTE_PATH = '/v1/items/note';

export interface Note {
  id: number;
  /** 正文（# 开头的话题照原样，界面里淡一档） */
  text: string;
  images: NoteImage[];
  /** 哔哩哔哩专栏的正文（哔哩哔哩这条线第 07 张）：MD，图留在原来的位置，地址就是 images 里的 src；有它的排成一篇文章。别的图文是 null */
  body: string | null;
  /** 转发的动态里的原动态（哔哩哔哩这条线第 11 张）；不是转发的是 null */
  original: NoteOriginal | null;
  comments: NoteComment[];
  /** 存的时候原网站上一共多少条评论，回复也算（哔哩哔哩这条线第 09 张）；平台没给是 null */
  total: number | null;
  /** 视频笔记的视频（小红书这条线第 06 张）：放哪个地址（下好了是资料库里的，没下是网上的）、画面多宽多高；图文是 null。封面是 images 的第一张 */
  video: NoteVideo | null;
  /** 只在备份里的图、视频（待定第 163 张，和推文详情的同一份）：打不开的盖替换图和「从备份恢复」；没有、读不懂是 null */
  backup: DetailBackup | null;
}

/** 下没下（和推文详情里的一样）：done 存好了、pending 在下、failed 没下成、remote 不下载、gone 原网站已经拿不到了 */
export type NoteFileState = 'done' | 'pending' | 'failed' | 'remote' | 'gone';

export interface NoteVideo {
  src: string;
  width: number;
  height: number;
  /** 视频/ 里的文件名：单独下载、删除已下载的、导出时说是哪一个 */
  file: string;
  state: NoteFileState;
  /** 转文字转到哪了（小红书这条线第 08 张，和推文详情里每个视频带的一样）；没转过是 null */
  transcript: Transcript | null;
  /** 网站说这段视频没有声音（Instagram这条线第 07 张）：文字稿那里写明，不给「转写」 */
  silent: boolean;
}

export interface NoteImage {
  src: string;
  width: number;
  height: number;
  /** 图片/ 里的文件名（待定第 163 张）：只在备份里的照它认，看大图、右键里单独下载、删除已下载的照它；资料库还没记这张（刚收下）是 null */
  file: string | null;
  /** 打不开时替换图写「原图已不可访问」（不下载、原网站拿不到了）还是「本机文件已丢失」照它 */
  state: NoteFileState;
  /** 实况图会动的那一段；不是实况图（Reddit 的图都不是）是 null */
  live: NoteLive | null;
  /** 这一张其实是一段视频（Instagram这条线第 03 张：多张图里夹着的），这张图是它的封面；是图的是 null。单独一段视频的在 Note.video */
  video: NoteVideo | null;
}

/** 实况图会动的那一段（小红书这条线第 07 张，小红书、抖音图文）：一小段 MP4，放哪个地址（下好了是资料库里的，没下是网上的）、视频/ 里叫什么、下没下 */
export interface NoteLive {
  src: string;
  /** 资料库还没记它（刚收下）是 null */
  file: string | null;
  state: NoteFileState;
}

/** 转发的动态里的原动态：专栏多一份照原来先后写的正文（body，和上面的一样）；原动态是视频、番剧、直播这些的，东西在 card */
export interface NoteOriginal {
  /** 已经删了、看不到了：别的几样都是空的 */
  gone: boolean;
  name: string;
  avatar: string | null;
  published: Date | null;
  /** 原动态在哪看 */
  url: string | null;
  title: string | null;
  text: string;
  body: string | null;
  images: NoteImage[];
  card: NoteCard | null;
}

/** 原动态里的那条视频、番剧、直播：点了打开 url；duration 是平台写的时长（12:36），视频才有 */
export interface NoteCard {
  title: string;
  url: string;
  cover: NoteImage | null;
  duration: string | null;
}

/** 收藏时存下的一条评论：作者自己回的 self（名字后面标「作者」，头像用作者的） */
export interface NoteComment {
  name: string;
  avatar: string | null;
  text: string;
  /** 平台上写的时间（「1天前」），收藏那一刻存下的原样 */
  time: string;
  likes: number | null;
  self: boolean;
  /** 下面四样哔哩哔哩才有（第 09 张）：置顶的、评论里的图、存下的回复（回复里没有再下一层）、还有几条回复没存 */
  pinned: boolean;
  images: NoteImage[];
  replies: NoteComment[];
  more: number;
}

const optional = <T>(value: unknown, ok: (v: unknown) => v is T): T | null | undefined => (value === undefined || value === null ? null : ok(value) ? value : undefined);
const isString = (v: unknown): v is string => typeof v === 'string';

function parseSize(raw: unknown): Pick<NoteImage, 'src' | 'width' | 'height'> | null {
  if (!isFields(raw) || typeof raw.src !== 'string' || !isCount(raw.width) || !isCount(raw.height) || raw.width === 0 || raw.height === 0) return null;
  return { src: raw.src, width: raw.width, height: raw.height };
}

const FILE_STATES = ['done', 'pending', 'failed', 'remote', 'gone'] as const;
const parseState = (raw: unknown) => FILE_STATES.find((one) => one === raw);

function parseLive(raw: unknown): NoteLive | null {
  if (!isFields(raw) || typeof raw.src !== 'string' || !raw.src) return null;
  const file = optional(raw.file, isString), state = parseState(raw.state);
  return file !== undefined && file !== '' && state ? { src: raw.src, file, state } : null;
}

function parseImage(raw: unknown): NoteImage | null {
  const size = parseSize(raw);
  if (!size || !isFields(raw)) return null;
  const file = optional(raw.file, isString), state = parseState(raw.state);
  // 不是实况图不写；写了读不懂整条读不懂
  const live = raw.live === undefined || raw.live === null ? null : parseLive(raw.live);
  if (raw.live != null && !live) return null;
  const video = raw.video == null ? null : parseVideo(raw.video);
  if (raw.video != null && !video) return null;
  return file !== undefined && file !== '' && state ? { ...size, file, state, live, video } : null;
}

function parseVideo(raw: unknown): NoteVideo | null {
  const size = parseSize(raw);
  if (!size || !isFields(raw) || typeof raw.file !== 'string' || !raw.file) return null;
  const state = parseState(raw.state);
  // 没转过不写；写了读不懂整条读不懂（半截的状态画成没转过，又叫人点「转写」）
  const transcript = raw.transcript === undefined ? null : parseTranscript(raw.transcript);
  if (raw.transcript !== undefined && !transcript) return null;
  return state ? { ...size, file: raw.file, state, transcript, silent: raw.silent === true } : null;
}

/** 一串都读得懂才算；没写是空的 */
function parseAll<T>(raw: unknown, parse: (one: unknown) => T | null): T[] | null {
  if (raw === undefined) return [];
  const all = Array.isArray(raw) ? raw.map(parse) : [null];
  return all.some((one) => one === null) ? null : (all as T[]);
}

function parseComment(raw: unknown): NoteComment | null {
  if (!isFields(raw) || typeof raw.name !== 'string' || typeof raw.text !== 'string' || typeof raw.time !== 'string') return null;
  const avatar = optional(raw.avatar, isString), likes = optional(raw.likes, isCount);
  const self = raw.self === undefined ? false : raw.self;
  const pinned = raw.pinned === undefined ? false : raw.pinned;
  const more = raw.more === undefined ? 0 : raw.more;
  const images = parseAll(raw.images, parseImage), replies = parseAll(raw.replies, parseComment);
  if (avatar === undefined || likes === undefined || typeof self !== 'boolean') return null;
  if (typeof pinned !== 'boolean' || !isCount(more) || !images || !replies) return null;
  return { name: raw.name, avatar, text: raw.text, time: raw.time, likes, self, pinned, images, replies, more };
}

const GONE: NoteOriginal = { gone: true, name: '', avatar: null, published: null, url: null, title: null, text: '', body: null, images: [], card: null };

function parseCard(raw: unknown): NoteCard | null {
  if (!isFields(raw) || typeof raw.title !== 'string' || !raw.title || typeof raw.url !== 'string' || !raw.url) return null;
  const cover = raw.cover == null ? null : parseImage(raw.cover), duration = optional(raw.duration, isString);
  return (raw.cover != null && !cover) || duration === undefined ? null : { title: raw.title, url: raw.url, cover, duration };
}

function parseOriginal(raw: unknown): NoteOriginal | null {
  if (!isFields(raw)) return null;
  if (raw.gone === true) return GONE;
  const images = parseAll(raw.images, parseImage), card = raw.card == null ? null : parseCard(raw.card);
  const [avatar, url, title, body] = [raw.avatar, raw.url, raw.title, raw.body].map((one) => optional(one, isString));
  const published = raw.published == null ? null : parseTime(raw.published);
  if (typeof raw.name !== 'string' || typeof raw.text !== 'string' || !images || (raw.card != null && !card)) return null;
  if (avatar === undefined || (raw.published != null && !published) || url === undefined || title === undefined || body === undefined) return null;
  return { gone: false, name: raw.name, avatar, published, url, title, text: raw.text, body, images, card };
}

export function parseNote(body: unknown): Note | null {
  if (!isFields(body) || !isInteger(body.id) || typeof body.text !== 'string' || !Array.isArray(body.images)) return null;
  const images = body.images.map(parseImage);
  const comments = parseAll(body.comments, parseComment), total = optional(body.total, isCount);
  const video = body.video === undefined || body.video === null ? null : parseVideo(body.video);
  const text = optional(body.body, isString);
  const original = body.original == null ? null : parseOriginal(body.original);
  if (body.original != null && !original) return null;
  if (images.some((one) => one === null) || !comments || total === undefined || text === undefined || (body.video != null && !video)) return null;
  const backup = body.backup === undefined ? null : parseDetailBackup(body.backup);
  return { id: body.id, text: body.text, images: images as NoteImage[], body: text, original, comments, total, video, backup };
}
