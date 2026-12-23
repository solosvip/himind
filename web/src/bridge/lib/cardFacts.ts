// 列表那一行各种卡片要的数据（protocol.ts 的 Item 里 article、note、video、file 这四样）：检查里的假外框整份给；
// 后台只写一两样（文章写摘要 summary、Reddit 的版块 place，图文写几张图 note_count，视频写时长 duration），这里照那一行的标题（lead）和配图补成整份。
// 没有是 null，读不懂是 undefined。
import { isCount, isFields, isInteger } from './guards';
import type { ArticleFacts, FileFacts, Media, NoteFacts, VideoFacts } from './protocol';

export interface CardFacts {
  article: ArticleFacts | null;
  note: NoteFacts | null;
  video: VideoFacts | null;
  file: FileFacts | null;
}

/** 一条的四样卡片数据：有一样读不懂是 undefined（整条算读不懂，不半截显示） */
export function cardFacts(raw: Record<string, unknown>, lead: string, media: Media[]): CardFacts | undefined {
  // 后台的文章（公众号这条线第 02 张）不写 article，写 summary：标题是 lead，封面就在配图里；检查里的假外框照旧给 article
  const article =
    raw.article !== undefined ? parseArticle(raw.article) : raw.summary === undefined ? null : backendArticle(lead, raw.summary, raw.place);
  // 后台的图文（公众号的小绿书，第 08 张；小红书，小红书这条线第 02 张）不写 note，写 note_count：标题是 lead、封面是配图的第一张；
  // 点赞数是那一行 stats 的 likes（小红书有，小绿书没有）
  const likes = isFields(raw.stats) && isCount(raw.stats.likes) ? raw.stats.likes : null;
  const note =
    raw.note !== undefined ? parseNoteFacts(raw.note) : raw.note_count === undefined ? null : backendNote(lead, raw.note_count, media, likes, raw.duration);
  // 后台的视频（抖音，抖音这条线第 02 张）不写 video，写时长 duration（写了 note_count 的是小红书的视频笔记，上面当图文画）：标题、封面同上。
  // 抖音的作品都带时长（2026-12-17 真页面上几十条都有）；万一没写，卡片照没有数据画（没封面）。
  // 本机的视频（电脑上的文件第 01 张）来源是 video：类型、大小在 file 里；苹果系统放不了的没有时长
  const file = raw.file === undefined ? null : parseFileFacts(raw.file);
  const local = raw.source === 'video' && file ? { ext: file.ext, size: file.size } : null;
  const backendVideoRow = raw.video === undefined && raw.note_count === undefined && (raw.duration !== undefined || local !== null);
  const video = raw.video !== undefined ? parseVideoFacts(raw.video) : backendVideoRow ? backendVideo(lead, raw.duration, media, local) : null;
  if (article === undefined || note === undefined || video === undefined || file === undefined) return undefined;
  return { article, note, video, file };
}

/** 封面、画面这类有宽高的图：没写是 null，读不懂是 undefined */
export function parseSized(raw: unknown): { width: number; height: number } | null | undefined {
  if (raw === undefined || raw === null) return null;
  if (!isFields(raw) || !isInteger(raw.width) || !isInteger(raw.height) || raw.width <= 0 || raw.height <= 0) return undefined;
  return { width: raw.width, height: raw.height };
}

/** 读不懂是 undefined */
function parseVideoFacts(raw: unknown): VideoFacts | undefined {
  if (!isFields(raw) || typeof raw.title !== 'string') return undefined;
  const c = raw.cover;
  const size = c === undefined || c === null ? null : isFields(c) && typeof c.src === 'string' ? parseSized(c) : undefined;
  const cover = size && isFields(c) && typeof c.src === 'string' ? { src: c.src, ...size } : size === null ? null : undefined;
  const duration = raw.duration === undefined || raw.duration === null ? null : typeof raw.duration === 'string' ? raw.duration : undefined;
  const f = raw.file;
  const fileOk = isFields(f) && typeof f.ext === 'string' && typeof f.size === 'string';
  const file = f === undefined || f === null ? null : fileOk ? { ext: f.ext as string, size: f.size as string } : undefined;
  if (cover === undefined || duration === undefined || file === undefined) return undefined;
  return { title: raw.title, cover, duration, file };
}

/** 读不懂是 undefined */
function parseFileFacts(raw: unknown): FileFacts | undefined {
  if (!isFields(raw) || typeof raw.name !== 'string' || typeof raw.ext !== 'string' || typeof raw.size !== 'string') return undefined;
  const pages = raw.pages === undefined || raw.pages === null ? null : isCount(raw.pages) && raw.pages > 0 ? raw.pages : undefined;
  const summary = raw.summary === undefined || raw.summary === null ? '' : typeof raw.summary === 'string' ? raw.summary : undefined;
  if (pages === undefined || summary === undefined) return undefined;
  return { name: raw.name, ext: raw.ext, size: raw.size, pages, summary };
}

/** 读不懂是 undefined */
function parseNoteFacts(raw: unknown): NoteFacts | undefined {
  if (!isFields(raw) || typeof raw.title !== 'string' || !isInteger(raw.count) || raw.count < 0) return undefined;
  const likes = raw.likes === undefined || raw.likes === null ? null : isInteger(raw.likes) && raw.likes >= 0 ? raw.likes : undefined;
  const c = raw.cover;
  const coverOk = isFields(c) && typeof c.src === 'string' && isInteger(c.width) && isInteger(c.height) && c.width > 0 && c.height > 0;
  const cover = c === undefined || c === null ? null : coverOk ? { src: c.src as string, width: c.width as number, height: c.height as number } : undefined;
  const v = raw.video;
  const video = v === undefined || v === null ? null : isFields(v) && (v.duration === undefined || v.duration === null || typeof v.duration === 'string')
    ? { duration: typeof v.duration === 'string' ? v.duration : null } : undefined;
  if (likes === undefined || cover === undefined || video === undefined) return undefined;
  return { title: raw.title, cover, count: raw.count, likes, video };
}

/** 后台给的文章那一行：摘要、版块（Reddit 的 r/…，Reddit这条线第 02 张；别的不写）读不懂是 undefined */
function backendArticle(title: string, summary: unknown, place: unknown): ArticleFacts | undefined {
  if (typeof summary !== 'string' || (place !== undefined && typeof place !== 'string')) return undefined;
  return { title, summary, where: place ?? null, generating: false };
}

/** 后台给的视频那一行（抖音）：时长读不懂是 undefined；封面是配图头一样（视频，封面当它的缩略图），还没有缩略图时是 null */
function backendVideo(title: string, duration: unknown, media: Media[], file: VideoFacts['file']): VideoFacts | undefined {
  if (typeof duration !== 'string' && !(duration === undefined && file)) return undefined;
  const first = media[0];
  return { title, cover: first?.thumb ? { src: first.thumb, width: first.width, height: first.height } : null, duration: duration ?? null, file };
}

/** 后台给的图文那一行（公众号的小绿书）：几张图读不懂是 undefined；封面是列表那张缩略图，详情要到全部的图以前先照它画 */
function backendNote(title: string, count: unknown, media: Media[], likes: number | null, duration: unknown): NoteFacts | undefined {
  // 0 张的是没有图的动态（哔哩哔哩，哔哩哔哩这条线第 02 张）：照图文画，卡片上没有封面
  if (!isInteger(count) || count < 0 || (duration !== undefined && typeof duration !== 'string')) return undefined;
  const first = media[0];
  // 视频笔记：配图头一样是视频（封面当它的缩略图），时长写在那一行的 duration（小红书这条线第 06 张）
  const video = first?.kind === 'video' ? { duration: duration ?? null } : null;
  return { title, cover: first?.thumb ? { src: first.thumb, width: first.width, height: first.height } : null, count, likes, video };
}

function parseArticle(raw: unknown): ArticleFacts | undefined {
  if (!isFields(raw) || typeof raw.title !== 'string' || typeof raw.summary !== 'string') return undefined;
  const text = (value: unknown) => (value === undefined || value === null ? null : typeof value === 'string' ? value : undefined);
  const where = text(raw.where);
  const generating = raw.generating === undefined ? false : raw.generating;
  if (where === undefined || typeof generating !== 'boolean') return undefined;
  return { title: raw.title, summary: raw.summary, where, generating };
}
