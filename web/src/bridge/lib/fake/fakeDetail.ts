// 假外框照后台的样子回一条的详情（app/Sources/Agent/Library/Library+Detail.swift，第 1 段第 10 张工单）。
// 新原型里编的推文串、评论照写（评论的「2小时前」按保存时间往前推）；新原型里没有的（检查新存的那几条、?many 复制出来的），
// 照列表里那一行拼一份：只有第一条。检查要看引用、视频、长文、没下好的图时，经 __fakeShell.setDetail 换一份自己编的。
import { DETAIL_PATH } from '../detailProtocol';
import type { WireItem } from '../protocol';
import type { FakeReply } from './fakePages';
import { fakeFile } from './fakePaths';
import { face, picture } from './pictures';

/** 新原型里一条推文另外带的（列表用不上的那几样） */
export interface PrototypeExtras {
  thread: { text: string; images?: { w: number; h: number }[] }[];
  replies: { author: string; self: boolean; text: string; time: string; like: number }[];
}

export interface PrototypeAuthor {
  name: string;
  pic?: number | null;
}

export function answerDetail(
  items: readonly WireItem[],
  extras: ReadonlyMap<number, PrototypeExtras>,
  authors: Readonly<Record<string, PrototypeAuthor>>,
  custom: ReadonlyMap<number, unknown>,
  path: string,
  params: URLSearchParams,
): FakeReply | null {
  if (path !== DETAIL_PATH) return null;
  const id = Number(params.get('id'));
  if (!Number.isInteger(id) || id <= 0) return { status: 400, body: { error: 'id 要收藏的编号' } };
  const item = items.find((one) => one.id === id);
  if (!item || item.needs_completion) return { status: 404, body: { error: '此收藏没有详情，可能已被删除，或仅保存了链接、尚未补全' } };
  const own = custom.get(id);
  if (own) return { status: 200, body: own };
  return { status: 200, body: wireDetail(item, extras.get(id), authors) };
}

function wireDetail(item: WireItem, extra: PrototypeExtras | undefined, authors: Readonly<Record<string, PrototypeAuthor>>) {
  const person = (handle: string) => {
    const author = authors[handle];
    return { author_handle: handle, author_name: author?.name ?? handle, ...(author?.pic == null ? {} : { avatar: face(author.pic) }) };
  };
  const statusUrl = (handle: string, id: string) => `https://x.com/${handle}/status/${id}`;
  const root = {
    id: String(item.id),
    url: item.url,
    author_handle: item.author_handle,
    author_name: item.author_name ?? item.author_handle,
    ...(item.avatar ? { avatar: item.avatar } : {}),
    text: item.lead,
    published_at: item.published_at,
    ...(item.stats ? { stats: item.stats } : {}),
    // 文件名照第几张编号（视频是封面的；按意思搜的假命中照这个编号，fakeSemantic.ts）
    media: (item.media ?? []).map((one, n) => ({ ...medium(one.kind, one.width, one.height, one.thumb), file: `${n + 1}.${one.kind === 'clip' ? 'mp4' : 'webp'}` })),
    quote: [],
  };
  const thread = (extra?.thread ?? []).map((one, n) => ({
    id: `${item.id}-${n + 2}`,
    url: statusUrl(item.author_handle, `${item.id}${n + 2}`),
    ...person(item.author_handle),
    text: one.text,
    published_at: item.published_at,
    media: (one.images ?? []).map((image, k) => medium('image', image.w, image.h, picture(item.id * 13 + n * 4 + k, image.w, image.h))),
    quote: [],
  }));
  const saved = Date.parse(item.saved_at);
  const comments = (extra?.replies ?? []).map((reply, n) => ({
    post: {
      id: `${item.id}-r${n + 1}`,
      url: statusUrl(reply.author, `${item.id}9${n + 1}`),
      ...person(reply.author),
      text: reply.text,
      published_at: new Date(saved - ago(reply.time)).toISOString(),
      stats: { likes: reply.like },
      media: [],
      quote: [],
    },
    by_author: reply.self,
    replies: [],
  }));
  return { id: item.id, source: item.source, url: item.url, saved_at: item.saved_at, file: fakeFile(item), root, thread, comments };
}

function medium(kind: string, width: number, height: number, src: string | null | undefined) {
  return { kind, width, height, ...(src ? { src, state: 'done' } : { state: 'pending' }) };
}

/** 「2小时前」「1天前」「30分钟前」有多久（毫秒）；读不懂的当刚刚 */
function ago(text: string): number {
  const match = text.match(/^(\d+)(分钟|小时|天)前$/);
  if (!match) return 0;
  const unit = { 分钟: 60_000, 小时: 3_600_000, 天: 86_400_000 }[match[2] as '分钟' | '小时' | '天'];
  return Number(match[1]) * unit;
}
