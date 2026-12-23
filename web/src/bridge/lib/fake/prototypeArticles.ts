// 新原型里文章类来源（公众号、Reddit、网页；新原型/数据-收藏.js，?authors=many 时还有 数据-生成.js 编的）换成后台回列表的样子，
// 加上网页存下来的正文（网页这条线第 02 张，照后台回的样子，正文由新原型里的要点、步骤拼成）。只在网址后面加 ?sources=all 时读（别的检查只看 X，条数、侧栏都不变）。
// 编号从 ARTICLE_IDS 起排，和推文（从 1 起，?many 时往上排到几十万）不撞；网址照各平台的样子编一个。
// 公众号、Reddit 的作者在新原型的 wechatAccounts、redditUsers 里（键相当于账号编号）；网页按网站分：作者编号是网站的键、名字是网站名；第一个网站有图标，别的没有。
// Reddit 帖子点开是帖子的详情（Reddit这条线第 02 张）：照后台的样子另编一份（prototypeReddit.ts）。
import type { WireItem } from '../protocol';
import type { SavedArticle } from '../articleProtocol';
import { face, picture } from './pictures';
import { redditDetail } from './prototypeReddit';

/** 文章的编号从这里起 */
export const ARTICLE_IDS = 10_000_001;

const SOURCES = { wechat: 'wechat', reddit: 'reddit', web: 'web' } as const;
type ArticleSource = keyof typeof SOURCES;
const isArticle = (source: string): source is ArticleSource => source in SOURCES;

interface PrototypeSection {
  type: '要点' | '步骤' | '金句' | '数据';
  title?: string;
  items?: string[];
  text?: string;
}

interface PrototypeArticle {
  source: string;
  author: string;
  /** 网页的网站名 */
  site?: string;
  /** Reddit 的版块、赞数、评论数 */
  sub?: string;
  score?: number;
  comments?: number;
  saved: string;
  title: string;
  summary: string;
  cover?: { src: string; w?: number; h?: number };
  status?: string;
  read?: boolean;
  starred?: boolean;
  trashed?: boolean;
  cats?: string[];
  /** 新原型的 AI 阅读页：已生成、生成中（只剩列表那一行的「正在生成阅读页」还照它写） */
  page?: string;
  sections?: PrototypeSection[];
}

interface PrototypeAccount {
  name: string;
  handle?: string;
  pic?: number | null;
}

/** 文章和网页存下来的正文（按编号）；Reddit 帖子的详情（按编号，后台给窗口的样子） */
export function prototypeArticles(data: unknown): { items: WireItem[]; pages: Map<number, Partial<SavedArticle>>; reddit: Map<number, unknown> } {
  const prototype = (data ?? {}) as {
    items?: PrototypeArticle[];
    categories?: { id: string }[];
    wechatAccounts?: Record<string, PrototypeAccount>;
    redditUsers?: Record<string, PrototypeAccount>;
  };
  const known = (prototype.categories ?? []).map((one) => one.id);
  const accounts = (source: ArticleSource) => (source === 'wechat' ? prototype.wechatAccounts : source === 'reddit' ? prototype.redditUsers : undefined) ?? {};
  const pages = new Map<number, Partial<SavedArticle>>();
  const reddit = new Map<number, unknown>();
  const items = (prototype.items ?? [])
    .filter((item) => isArticle(item.source))
    .map((item, index): WireItem => {
      const id = ARTICLE_IDS + index;
      const source = item.source as ArticleSource;
      const account = accounts(source)[item.author];
      const name = source === 'web' ? (item.site ?? item.author) : (account?.name ?? item.author);
      // 封面：新原型的图是网上的，换成按编号画的（宽高照原图），和后台一样写在配图里
      const cover = item.cover ? { width: item.cover.w ?? 960, height: item.cover.h ?? 640 } : null;
      const generating = item.page === '生成中';
      const at = localTime(item.saved);
      if (source === 'web') {
        const page = { byline: null, published: null, recognized: true, problem: null, live: null };
        pages.set(id, { original: false, text: webText(item), page });
      }
      const url =
        source === 'wechat'
          ? `https://mp.weixin.qq.com/s/${id}`
          : source === 'reddit'
            ? `https://www.reddit.com/${item.sub ?? 'r/all'}/comments/${id}/`
            : `https://${item.author}.example.com/${id}`;
      if (source === 'reddit') {
        const size = item.cover ? { w: item.cover.w ?? 960, h: item.cover.h ?? 640 } : null;
        const seed = { id, url, author: account?.handle ?? item.author, pic: account?.pic ?? null, board: item.sub ?? 'r/all', title: item.title, at };
        reddit.set(id, redditDetail({ ...seed, score: item.score ?? 0, comments: item.comments ?? 0, cover: size }));
      }
      return {
        id,
        source,
        url,
        author_id: item.author,
        author_handle: account?.handle ?? item.author,
        author_name: name,
        avatar: account?.pic == null ? null : face(account.pic),
        lead: item.title,
        saved_at: at,
        // 文章不知道是什么时候发的，按收藏的时间
        published_at: at,
        read: item.read ?? item.status === '已读',
        starred: item.starred ?? item.status === '标星',
        ...(item.trashed ? { trashed: true } : {}),
        categories: known.map((cat, n) => (item.cats?.includes(cat) ? n + 1 : 0)).filter((n) => n > 0),
        ...(cover
          ? {
              media: [
                {
                  kind: 'image' as const,
                  width: cover.width,
                  height: cover.height,
                  thumb: picture(id, 720, Math.round((720 * cover.height) / cover.width)),
                },
              ],
            }
          : {}),
        article: { title: item.title, summary: item.summary, where: item.sub ?? null, generating },
      };
    })
    .sort((a, b) => b.saved_at.localeCompare(a.saved_at));
  return { items, pages, reddit };
}

/** 内容.md 去掉开头那几行以后的样子 */
function webText(item: PrototypeArticle): string {
  const parts = (item.sections ?? []).flatMap((one) => [
    ...(one.title ? [`## ${one.title}`] : []),
    ...(one.items ? [one.items.map((line, n) => (one.type === '步骤' ? `${n + 1}. ${line}` : `- ${line}`)).join('\n')] : []),
    ...(one.text ? [`> ${one.text}`] : []),
  ]);
  return [`# ${item.title}`, item.summary, ...parts].join('\n\n') + '\n';
}

function localTime(text: string): string {
  const at = new Date(text.replace(' ', 'T'));
  if (Number.isNaN(at.getTime())) throw new Error(`新原型里的时间读不懂：${text}`);
  return at.toISOString();
}
