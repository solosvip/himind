// 新原型里图文类来源（小红书、Instagram；新原型/数据-收藏.js）换成后台回列表的样子，加上每条的详情（全部的图、正文、存下的评论；第 1 段第 32 张工单）。
// 只在网址后面加 ?sources=all 时读（别的检查只看 X）。编号从 NOTE_IDS 起排，和推文、文章不撞；网址照各平台的样子编一个。
// 作者在新原型的 xhsAuthors、insAuthors 里（键相当于账号编号）。新原型的图是网上的，换成按编号画的（宽高照原图）；
// 评论里别人的头像有图号的画一张，没有的（null）留空、网页画单字头像；作者自己回的（self）用作者的头像。
import type { WireItem } from '../protocol';
import type { Note } from '../noteProtocol';
import { face, picture } from './pictures';

/** 图文的编号从这里起 */
export const NOTE_IDS = 11_000_001;
/** 卡片上那张缩略图多宽（高按比例） */
const THUMB_W = 480;

const SOURCES = { xhs: 'xhs', ins: 'ins' } as const;
type NoteSource = keyof typeof SOURCES;
const isNote = (source: string): source is NoteSource => source in SOURCES;

interface PrototypeImage {
  w: number;
  h: number;
}

interface PrototypeComment {
  name?: string;
  pic?: number | null;
  text: string;
  time: string;
  like?: number;
  self?: boolean;
}

interface PrototypeNote {
  id: string;
  source: string;
  author: string;
  saved: string;
  title: string;
  text: string;
  likes?: number;
  images?: PrototypeImage[];
  status?: string;
  read?: boolean;
  starred?: boolean;
  trashed?: boolean;
  cats?: string[];
  comments?: PrototypeComment[];
}

interface PrototypeAccount {
  name: string;
  handle?: string;
  pic?: number | null;
}

/** 图文和它们的详情（按编号） */
export function prototypeNotes(data: unknown): { items: WireItem[]; notes: Map<number, Note> } {
  const prototype = (data ?? {}) as {
    items?: PrototypeNote[];
    categories?: { id: string }[];
    xhsAuthors?: Record<string, PrototypeAccount>;
    insAuthors?: Record<string, PrototypeAccount>;
  };
  const known = (prototype.categories ?? []).map((one) => one.id);
  const accounts = (source: NoteSource) => (source === 'xhs' ? prototype.xhsAuthors : prototype.insAuthors) ?? {};
  const notes = new Map<number, Note>();
  const items = (prototype.items ?? [])
    .filter((item) => isNote(item.source))
    .map((item, index): WireItem => {
      const id = NOTE_IDS + index;
      const source = item.source as NoteSource;
      const account = accounts(source)[item.author];
      const avatar = account?.pic == null ? null : face(account.pic);
      const images = (item.images ?? []).map((one, k) => ({
        src: picture(id * 7 + k, one.w, one.h),
        width: one.w,
        height: one.h,
        file: `${k + 1}.webp`,
        state: 'done' as const,
        live: null,
        video: null,
      }));
      const first = images[0];
      const at = localTime(item.saved);
      notes.set(id, {
        id,
        text: item.text,
        images,
        body: null,
        original: null,
        comments: (item.comments ?? []).map((one) => ({
          name: one.self ? (account?.name ?? item.author) : (one.name ?? ''),
          avatar: one.self ? avatar : one.pic == null ? null : face(one.pic),
          text: one.text,
          time: one.time,
          likes: one.like ?? null,
          self: one.self === true,
          pinned: false,
          images: [],
          replies: [],
          more: 0,
        })),
        total: null,
        video: null,
        backup: null,
      });
      return {
        id,
        source,
        url: source === 'xhs' ? `https://www.xiaohongshu.com/explore/${id}` : `https://www.instagram.com/p/${id}/`,
        author_id: item.author,
        author_handle: account?.handle ?? item.author,
        author_name: account?.name ?? item.author,
        avatar,
        lead: item.title,
        saved_at: at,
        published_at: at,
        read: item.read ?? item.status === '已读',
        starred: item.starred ?? item.status === '标星',
        ...(item.trashed ? { trashed: true } : {}),
        categories: known.map((cat, n) => (item.cats?.includes(cat) ? n + 1 : 0)).filter((n) => n > 0),
        note: {
          title: item.title,
          count: images.length,
          ...(item.likes === undefined ? {} : { likes: item.likes }),
          ...(first ? { cover: { src: picture(id * 7, THUMB_W, Math.round((THUMB_W * first.height) / first.width)), width: first.width, height: first.height } } : {}),
        },
      };
    })
    .sort((a, b) => b.saved_at.localeCompare(a.saved_at));
  return { items, notes };
}

function localTime(text: string): string {
  const at = new Date(text.replace(' ', 'T'));
  if (Number.isNaN(at.getTime())) throw new Error(`新原型里的时间读不懂：${text}`);
  return at.toISOString();
}
