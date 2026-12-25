// 新原型里的视频（抖音、哔哩哔哩、YouTube 在 新原型/数据-收藏.js，自己拖进来的本机视频在 数据-文件.js）和文件（PDF、MD，数据-文件.js）
// 换成后台回列表的样子，加上每条的详情（第 1 段第 33 张工单）。只在网址后面加 ?sources=all 时读（别的检查只看 X）。
// 编号从 VIDEO_IDS、FILE_IDS 起排，和推文、文章、图文不撞；平台视频的网址照各平台的样子编一个，本机的没有网址。
// 新原型的图是网上的，换成按编号画的（宽高照原图）；MD 里写的网上的图也换成画的（检查不连外网）。
// 样例里的本机视频、PDF 没有真文件：本机视频不能直接播（play 不给），PDF 只有排好的前几页（view 不给）。
import type { WireItem } from '../protocol';
import { fakeYouTubeEmbed } from './checkFiles';
import { face, picture } from './pictures';
import { youtubeDetail } from './prototypeYouTube';

export const VIDEO_IDS = 12_000_001;
export const FILE_IDS = 13_000_001;
/** 卡片上的封面多宽（高按比例） */
const THUMB_W = 480;

const PLATFORMS = ['douyin', 'bili', 'youtube'] as const;
type Platform = (typeof PLATFORMS)[number];
const isPlatform = (source: string): source is Platform => (PLATFORMS as readonly string[]).includes(source);

interface PrototypePic {
  w: number;
  h: number;
}

interface PrototypeMedia {
  id: string;
  source: string;
  author?: string;
  saved: string;
  title: string;
  summary?: string;
  dur?: string;
  cover?: PrototypePic;
  file?: string;
  ext?: string;
  size?: string;
  pageCount?: number;
  pages?: string[][];
  md?: string;
  transcript?: ({ t: string; text: string } | [string, string])[];
  status?: string;
  read?: boolean;
  starred?: boolean;
  trashed?: boolean;
  cats?: string[];
}

interface PrototypeAccount {
  name: string;
  handle?: string;
  pic?: number | null;
}

/** 详情照后台回的样子（protocol 的蛇形写法），按编号 */
export type WireMedia = Record<string, unknown> & { id: number; kind: 'video' | 'pdf' | 'md' };

const URLS: Record<Platform, (id: number) => string> = {
  douyin: (id) => `https://www.douyin.com/video/${id}`,
  bili: (id) => `https://www.bilibili.com/video/av${id}`,
  youtube: (id) => `https://www.youtube.com/watch?v=hm${id}`,
};

/** 视频、文件和它们的详情 */
export function prototypeMedia(data: unknown): { items: WireItem[]; details: Map<number, WireMedia>; posts: Map<number, unknown> } {
  const prototype = (data ?? {}) as {
    items?: PrototypeMedia[];
    categories?: { id: string }[];
    douyinAuthors?: Record<string, PrototypeAccount>;
    biliAuthors?: Record<string, PrototypeAccount>;
    ytAuthors?: Record<string, PrototypeAccount>;
  };
  const known = (prototype.categories ?? []).map((one) => one.id);
  const accounts: Record<Platform, Record<string, PrototypeAccount>> = {
    douyin: prototype.douyinAuthors ?? {},
    bili: prototype.biliAuthors ?? {},
    youtube: prototype.ytAuthors ?? {},
  };
  const details = new Map<number, WireMedia>();
  const all = prototype.items ?? [];
  const common = (item: PrototypeMedia, id: number) => {
    const at = localTime(item.saved);
    return {
      id,
      source: item.source,
      lead: item.title,
      saved_at: at,
      published_at: at,
      read: item.read ?? item.status === '已读',
      starred: item.starred ?? item.status === '标星',
      ...(item.trashed ? { trashed: true } : {}),
      categories: known.map((cat, n) => (item.cats?.includes(cat) ? n + 1 : 0)).filter((n) => n > 0),
    };
  };
  const videos = all
    .filter((item) => isPlatform(item.source) || item.source === 'video')
    .map((item, index): WireItem => {
      const id = VIDEO_IDS + index;
      const cover = item.cover ? { src: picture(id, THUMB_W, Math.round((THUMB_W * item.cover.h) / item.cover.w)), width: item.cover.w, height: item.cover.h } : undefined;
      details.set(id, {
        id,
        kind: 'video',
        summary: item.summary ?? '',
        lines: (item.transcript ?? []).map((one) => (Array.isArray(one) ? { at: one[0], text: one[1] } : { at: one.t, text: one.text })),
        ...(isPlatform(item.source) && item.cover ? { ratio: { width: item.cover.w, height: item.cover.h } } : {}),
        // YouTube 嵌着放（第 05 张）：指向检查摆着的假中转页
        ...(item.source === 'youtube' ? { embed: fakeYouTubeEmbed(`hm${id}`) } : {}),
        // 哔哩哔哩的后台一律带着这一集叫什么、下没下（哔哩哔哩这条线第 06 张）
        ...(item.source === 'bili' ? { file: '1.mp4', state: 'remote' } : {}),
      });
      const video = { title: item.title, ...(cover ? { cover } : {}), ...(item.dur ? { duration: item.dur } : {}) };
      if (!isPlatform(item.source)) {
        return { ...common(item, id), url: '', author_id: '', author_handle: '', author_name: '', avatar: null, video: { ...video, file: { ext: item.ext ?? '', size: item.size ?? '' } } };
      }
      const account = accounts[item.source][item.author ?? ''];
      return {
        ...common(item, id),
        url: URLS[item.source](id),
        author_id: item.author ?? '',
        author_handle: account?.handle ?? item.author ?? '',
        author_name: account?.name ?? item.author ?? '',
        avatar: account?.pic == null ? null : face(account.pic),
        video,
      };
    });
  const files = all
    .filter((item) => item.source === 'file')
    .map((item, index): WireItem => {
      const id = FILE_IDS + index;
      if (item.md !== undefined) details.set(id, { id, kind: 'md', text: offline(item.md, id) });
      else details.set(id, { id, kind: 'pdf', pages: item.pages ?? [], page_count: item.pageCount ?? 0 });
      return {
        ...common(item, id),
        url: '',
        author_id: '',
        author_handle: '',
        author_name: '',
        avatar: null,
        file: {
          name: item.file ?? item.title,
          ext: item.ext ?? '',
          size: item.size ?? '',
          ...(item.pageCount ? { pages: item.pageCount } : {}),
          ...(item.summary ? { summary: item.summary } : {}),
        },
      };
    });
  const newest = (a: WireItem, b: WireItem) => b.saved_at.localeCompare(a.saved_at);
  // YouTube 的详情（标题简介能翻、数字那一行，第 05 张）：和视频详情那份分开要，照后台的样子编
  const summary = (one: WireItem) => all.find((m) => m.title === one.lead)?.summary ?? '';
  const posts = new Map(videos.filter((one) => one.source === 'youtube').map((one) => [one.id, youtubeDetail(one, summary(one))]));
  return { items: [...videos.sort(newest), ...files.sort(newest)], details, posts };
}

/** MD 里写的网上的图（新原型用 picsum）换成画的，宽高照网址里写的 */
function offline(text: string, id: number): string {
  return text.replace(/https:\/\/picsum\.photos\/id\/(\d+)\/(\d+)\/(\d+)/g, (_, seed: string, w: string, h: string) => `<${picture(id + Number(seed), Number(w), Number(h))}>`);
}

function localTime(text: string): string {
  const at = new Date(text.replace(' ', 'T'));
  if (Number.isNaN(at.getTime())) throw new Error(`新原型里的时间读不懂：${text}`);
  return at.toISOString();
}
