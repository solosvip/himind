// 网页和外框之间的消息（docs/adr/0007、0009），和外框那边的 app/Sources/Shell/BridgeMessage.swift 是同一份约定；
// 列表的格式照后台的 app/Sources/Shared/WindowAPI.swift。样例在 app/Tests/Samples/WindowMessages.json，两边的小测试都照它核对。
//   网页 → 外框：window.webkit.messageHandlers.himind.postMessage(…)
//   外框 → 网页：window.__himind.receive(…)
import { cardFacts } from './cardFacts';
import { isCount, isFields, isInteger, type Fields } from './guards';
import { parseAdded, parseAdding, type Adding, type AddSummary } from './localFilesProtocol';
import type { ImageFormat } from './saveProtocol';

export { isCount, isFields, isInteger } from './guards';
/** 叫外框弹面板选什么（pick） */
export type PickWhat = 'folder' | 'tweet-database' | 'higithub-export' | 'cover-image';
export { parseSized } from './cardFacts';

/** 外框只转这几条路（WindowAPI.forwarded）：列表的一段、按编号再要几条、时间轴的条数；设置页的几条在 settingsProtocol.ts，
 *  标记、分类在 markProtocol.ts、categoryProtocol.ts */
export const ITEMS_PATH = '/v1/items';
export const LOOKUP_PATH = '/v1/items/lookup';
/** 和一个 GitHub 项目相近的几个（RelatedAPI.path，GitHub这条线第 10 张），回话和 LOOKUP_PATH 一样 */
export const RELATED_PATH = '/v1/github/related';
export const COUNTS_PATH = '/v1/items/counts';
/** 一段最多几条（WindowAPI.maxLimit） */
export const MAX_LIMIT = 3000;

/** 窗口里的一块地方（网页坐标，从窗口左上角算） */
export interface Rect {
  x: number;
  y: number;
  w: number;
  h: number;
}

/** 网页 → 外框 */
export type Outgoing =
  | { type: 'ready' }
  /** body：PUT、POST 的正文（JSON 写成字），GET 不带 */
  | { type: 'request'; id: number; method: 'GET' | 'PUT' | 'POST'; path: string; body?: string }
  /** 在访达里显示：设置的资料库页（路径外框问后台），或看大图里刚存的图（外框只认它这次存过的路径），网页给不了任意路径；
   *  plugin 是浏览器插件的固定文件夹（插件跟着himind走第 01 张：外框先放好再选中它，回 {path}，后台没开也行） */
  | { type: 'reveal'; id: number; what: 'library' | 'plugin' }
  | { type: 'reveal'; id: number; what: 'saved' | 'exported'; path: string }
  // 一条收藏的 内容.md（公众号这条线第 21 张）、一条提示词的 提示词.md（提示词第 06 张）：只给编号，外框自己问后台在哪
  | { type: 'reveal'; id: number; what: 'item' | 'original' | 'prompt' | 'report'; item: number }
  /** 导出一张图（第 20 张工单，saveProtocol.ts）：src 只能是资料库里的原图或详情里记着的原网站地址，name 不带扩展名；
   *  folder 是 place 给过的文件夹（不写是「下载」）；外框回 {path} */
  | { type: 'save'; id: number; src: string; format: ImageFormat; name: string; folder?: string }
  /** 窗口最上面那一条里哪些地方是按钮：这些地方让给网页，其余空白处按住拖窗口 */
  | { type: 'controls'; rects: Rect[] }
  /** 红绿灯第一颗的圆心摆在哪 */
  | { type: 'traffic'; x: number; y: number }
  /** 菜单栏「显示」里那几项现在怎么写、点不点得了（外框照它改字、变灰） */
  | ({ type: 'menu' } & MenuState)
  /** 用浏览器打开网上的地址（推文里的链接、原帖）；外框只认 http、https，不回话 */
  | { type: 'open'; url: string }
  /** 用 Chrome 打开（插件跟着himind走第 01 张：装插件的引导打开扩展程序页 EXTENSIONS_PAGE）：外框只认 http、https 和一字不差的 EXTENSIONS_PAGE；
   *  回 response，打开了是 {}，没装 Chrome 是 409 和原因 */
  | { type: 'chrome'; id: number; url: string }
  /** 把这段字放进剪贴板（复制路径给 AI，第 17 张工单）；最多 MAX_COPY 个字，不回话 */
  | { type: 'copy'; text: string }
  /** 选一个文件夹（设置「备份」，第 27 张工单）、旧推文数据库文件（第 35 张）或 HiGitHub 的导出（GitHub这条线第 06 张）：外框弹系统的面板，回 {path}，点了取消是 {path: null} */
  | { type: 'pick'; id: number; what: PickWhat }
  /** 导出放哪（下载与导出，exportProtocol.ts）：为什么导、设置里选的每次询问没有、记着的文件夹（空字是「下载」）；外框回 placed */
  | { type: 'place'; id: number; for: 'items' | 'files' | 'setting'; ask: boolean; folder: string }
  /** 第一次打开时资料库放哪（第 1 段第 36 张，setupApi.ts）：换一个位置（外框弹面板，回 LibraryOffer，点了取消是 null）、
   *  就放这里（只认外框给网页看过的位置，回 {path}；已经定好了回 409）。这几样是外框自己的事，不经后台 */
  | { type: 'library'; id: number; action: 'pick' }
  | { type: 'library'; id: number; action: 'use'; path: string }
  /** 「取消添加」：正在收的拖进来的文件停下（电脑上的文件第 01 张，localFilesProtocol.ts） */
  | { type: 'cancelAdding' };

/** 一次最多放进剪贴板多少个字（外框的 BridgeMessage.maxCopy） */
export const MAX_COPY = 2_000_000;

/** 菜单栏「显示」那几项要的样子 */
export interface MenuState {
  /** 侧栏露着（写「隐藏侧栏」；收着写「显示侧栏」） */
  sidebar: boolean;
  /** 铺满着（写「恢复分栏」；没铺满写「铺满窗口阅读」） */
  full: boolean;
  /** 现在能不能铺满、恢复（开着详情、不是一次只显示一栏） */
  canFull: boolean;
  back: boolean;
  forward: boolean;
  /** 菜单栏那几项各是什么键（待定第 40 张）：操作 → 键（「alt+cmd+KeyS」），没有快捷键的是空字 */
  keys: Record<string, string>;
}

/** 菜单栏里点了哪一项（快捷键网页自己先接，没接住的才走菜单）；openSettings 是 himind 菜单里的「设置」⌘,（openAdvanced 是按住 ⌥ 换成的「高级设置」⌥⌘,，待定第 37 张），undo 是编辑菜单里的「撤销」⌘Z（第 15 张），
 *  selectAll 是「全选」⌘A（第 16 张），find、findAll 是「在此页中搜索」⌘F、「搜索全部内容」⇧⌘F（第 18 张），commandPalette 是「查找或执行操作」⌘K（第 19 张），ask 是「向助手提问」⌘J（助手第 05 张） */
const COMMANDS = [
  'toggleSidebar', 'toggleFull', 'back', 'forward', 'openSettings', 'openAdvanced', 'undo', 'selectAll', 'find', 'findAll', 'commandPalette', 'ask',
] as const;
export type Command = (typeof COMMANDS)[number];

/** Chrome 的扩展程序页（装插件的引导里「打开扩展程序页」；外框一字不差才认，ChromeOpener.extensionsPage） */
export const EXTENSIONS_PAGE = 'chrome://extensions';

/** 系统设置的「登录项与扩展」那一页（待定 07：后台要用户允许时列表上的按钮打开它；外框一字不差才认） */
export const LOGIN_ITEMS_SETTINGS = 'x-apple.systempreferences:com.apple.LoginItems-Settings.extension';

/** 外框 → 网页 */
export type Incoming =
  | { type: 'response'; id: number; status: number; body: unknown }
  /** approval：后台没开是因为要用户在系统设置的「登录项」里允许（待定 07），只在是时有 */
  | { type: 'agent'; online: boolean; approval?: true; restarting?: true }
  | { type: 'changed'; ids: number[] | null }
  /** 知识库变了（第 34 张工单，这一段只有检查里的假外框说）；分类名单变了（待定第 140 张：新建、改名、图标、说明、删掉、顺序、挪上一层） */
  | { type: 'kb'; ids?: string[] } | { type: 'categories' }
  /** 提示词变了的几条（提示词第 02 张）；空的是只有在来的那几条走到别处了 */
  | { type: 'prompts'; ids: number[] }
  /** 和助手说的话变了（助手第 05 张）：说完、停下、换了一段 */
  | { type: 'assistant' }
  | { type: 'active'; active: boolean }
  | { type: 'command'; name: Command }
  /** 资料库还没定放哪（第一次打开，第 1 段第 36 张）：出第一屏，先给「文稿」里那个（选到一半网页重新加载了，给最后看到的那个） */
  | { type: 'setup'; library: LibraryOffer }
  /** 到 source 那一页、打开 item 这一条（插件提示里点了「在 himind 里看」，himind://open?source=…&item=…；公众号这条线第 05 张） */
  | { type: 'show'; source: string; item: number }
  /** 外框在收拖进来的文件：拷到哪了、这一批收完了（电脑上的文件第 01 张） */
  | Adding
  | AddSummary;

/** 资料库放在哪的一个位置（第一屏给人看的，外框的 LibrarySetup.Offer） */
export interface LibraryOffer {
  /** 资料库文件夹的完整路径 */
  path: string;
  /** 给人看的写法：「文稿 › himind资料库」 */
  shown: string;
  /** 在网盘同步的文件夹里：网盘叫什么（劝阻）；不在是 null */
  cloud: string | null;
}

/** 列表里的一条（后台的 WindowAPI.Item） */
export interface Item {
  id: number;
  source: string;
  /** 来源里这一条的平台编号（知识库认收藏用「来源/编号」）；旧后台不给 */
  sourceId?: string;
  url: string;
  /** 作者编号（第 14 张工单，authorProtocol.ts：点名字去作者页）；只存了链接、还不知道是谁的是空的 */
  authorId: string;
  authorHandle: string;
  /** 作者的显示名字（保存时的）；后台没给时和 authorHandle 一样 */
  authorName: string;
  /** 头像的地址（himind://files/avatar/…，外框转给后台取）；还没下好是 null */
  avatar: string | null;
  /** 列表里显示的正文（X 是第一条的全文，长文是标题） */
  lead: string;
  /** 第一条推文里列表要显示的图，最多 4 张 */
  media: Media[];
  /** 原推文的互动数（保存、重新抓取那一刻的）；拿不到是 null */
  stats: Stats | null;
  /** 只存了链接、内容还没拿到（手机交来的链接后台补不全时）；用插件再存一次就补全 */
  needsCompletion: boolean;
  /** 读过没有、标没标星（第 12 张工单，markProtocol.ts） */
  read: boolean;
  starred: boolean;
  /** 在哪几个分类里（编号，照侧栏的顺序；第 13 张工单，categoryProtocol.ts） */
  categories: number[];
  /** 上面这些里哪几个是 AI 放的（快速决策和技能第 12 张）；没有时不写 */
  aiCategories?: number[];
  /** 一个分类都没进、AI 拿不准的：可能是哪几个，把握大的在前（快速决策和技能第 13 张）；没有时不写 */
  maybeCategories?: number[];
  /** 为什么收：记着哪几个原因，照原因表的顺序（快速决策和技能第 14 张，reasonProtocol.ts）；没有时不写 */
  reasons?: number[];
  /** 在废纸篓里（第 15 张工单，trashProtocol.ts）：列表默认不要它们，按编号再要、详情照样要得到 */
  trashed: boolean;
  /** 归档了、为什么（GitHub这条线第 14 张）：用户自己归的，或者在 GitHub 上取消了星标；这时 trashed 也是 true。没归档的不写 */
  archived?: 'user' | 'unstarred';
  /** 标了不给其他 AI 看（知识库第 07 张）；没标的不写 */
  withheld?: boolean;
  /** 第一条翻过了（第 23 张工单）：lead 是译文，行上标「译」；没翻过没有这一项 */
  translated?: true;
  /** 关键词搜索的结果里搜到的那句（待定第 44 张，后台 ItemSearch.snippet）：行上看不到搜到的词时，行下面露出它；不搜、没有时不写 */
  snippet?: string;
  savedAt: Date;
  publishedAt: Date;
  /** 文章类来源（公众号、Reddit、网页，第 31 张工单）列表那一行要的；推文没有 */
  article?: ArticleFacts;
  /** 图文类来源（小红书、Instagram，第 32 张工单）卡片要的，公众号的小绿书也有（公众号这条线第 08 张，有它就照图文的详情画）；推文没有 */
  note?: NoteFacts;
  /** 视频类来源（抖音、哔哩哔哩、YouTube、本机视频，第 33 张工单）卡片要的 */
  video?: VideoFacts;
  /** 文件（自己拖进来的 PDF、MD，第 33 张工单）一行要的 */
  file?: FileFacts;
}

/** 视频网格里的一张（新原型 视频.js 的 card）：标题、封面（宽高按原图，卡片按来源定的比例裁）、多长（「12:30」）；自己拖进来的本机文件还有类型和大小。
 *  这一段后台还不收视频，只有检查里的假外框给（docs/adr/0007）；简介、文字稿、能不能直接播在 mediaProtocol.ts */
export interface VideoFacts {
  title: string;
  cover: { src: string; width: number; height: number } | null;
  duration: string | null;
  file: { ext: string; size: string } | null;
}

/** 文件列表的一行（新原型 文件.js 的 row）：文件名、类型（PDF、MD）、大小（「2.4 MB」）、几页（MD 没有页）、一句话摘要。
 *  这一段后台还不收文件，只有检查里的假外框给；PDF 的页、MD 的全文在 mediaProtocol.ts */
export interface FileFacts {
  name: string;
  ext: string;
  size: string;
  pages: number | null;
  summary: string;
}

/** 卡片墙里的一张（新原型 图文.js 的 card）：标题、第一张图（缩略图和原图的宽高，卡片按它的比例占好位置）、一共几张、点赞数。
 *  后台现在只有公众号的小绿书是图文，只写几张图（cardFacts.ts 补成这一份，没有点赞数）；小红书、Instagram 的只有检查里的假外框给（docs/adr/0007）。
 *  全部的图、正文、评论在 noteProtocol.ts */
export interface NoteFacts {
  title: string;
  cover: { src: string; width: number; height: number } | null;
  count: number;
  likes: number | null;
  /** 视频笔记（小红书这条线第 06 张）：时长（「0:42」，后台没给是 null）；图文是 null */
  video: { duration: string | null } | null;
}

/** 文章列表的一行：标题、一两句摘要、在哪个版块（Reddit 的 r/…），阅读页还在生成（后台不写，只有检查里的假外框给）。
 *  封面在这一条的配图（media）里，带着原图的宽高 */
export interface ArticleFacts {
  title: string;
  summary: string;
  where: string | null;
  generating: boolean;
}

/** 列表里的一张图：原图多大（图下好之前就按它排好位置）、缩略图在哪（还没做好是 null；不下载的是原网站的地址，媒体下载第 01 张）。
 *  gone：原网站已经拿不到了，画「原图已不可访问」（只在拿不到时有）。video 是视频的封面（媒体下载第 03 张）：画播放标记，拿不到写「原视频已不可访问」 */
export interface Media {
  kind: 'image' | 'clip' | 'video';
  width: number;
  height: number;
  thumb: string | null;
  gone?: true;
  /** 拖进来的动图（GIF）：图片墙上写「GIF」、指到了才动 */
  moving?: true;
}

/** 互动数：哪一项拿不到是 null */
export interface Stats {
  replies: number | null;
  reposts: number | null;
  likes: number | null;
  views: number | null;
}

/** 列表里的一段（后台的 WindowAPI.Page） */
export interface Page {
  items: Item[];
  /** 这一段第一条在整张列表里排第几（从 0 数）；这一段是空的，是它该在的位置 */
  start: number;
  /** 整张列表一共几条；搜索时后台不数（null），另外用 counts 数（第 18 张工单） */
  total: number | null;
}

/** 时间轴用的条数（后台的 WindowAPI.Counts） */
export interface Counts {
  total: number;
  /** 最近、最早存的那条是什么时候存的；一条都没有时是 null */
  newest: Date | null;
  oldest: Date | null;
  /** 问的时候分的每一段里各几条，从早到晚 */
  counts: number[];
}

/** 列表里的一条在线上的样子：字段名用下划线，时间是 ISO 8601 */
export interface WireItem {
  id: number;
  source: string;
  source_id?: string;
  url: string;
  author_handle: string;
  lead: string;
  saved_at: string;
  published_at: string;
  /** 下面几样是第 09 张第三段加的：旧后台不给，按没有读 */
  author_name?: string;
  avatar?: string | null;
  media?: { kind: 'image' | 'clip' | 'video'; width: number; height: number; thumb: string | null; moving?: true }[];
  stats?: { replies: number | null; reposts: number | null; likes: number | null; views: number | null } | null;
  /** 第 24 张加的：旧后台不给，按已有内容读 */
  needs_completion?: boolean;
  /** 第 12 张加的：旧后台不给，按没读、没标星读 */
  read?: boolean;
  starred?: boolean;
  /** 第 13 张加的：旧后台不给，按不在哪个分类里读 */
  categories?: number[];
  /** 快速决策和技能第 12 张加的：里面有 AI 放的才写 */
  ai_categories?: number[];
  /** 快速决策和技能第 13 张加的：有拿不准的才写 */
  maybe_categories?: number[];
  reasons?: number[]; // 第 14 张加的：记着原因的才写
  /** 第 14 张加的：旧后台不给，按还不知道是谁的读 */
  author_id?: string;
  /** 第 15 张加的：只在废纸篓里的写，不写是不在废纸篓里 */
  trashed?: boolean;
  archived?: string;
  withheld?: boolean;
  /** 第 23 张加的：第一条翻过了才写 */
  translated?: boolean;
  /** 待定第 44 张加的：关键词搜索的结果里才写 */
  snippet?: string;
  /** 第 31 张加的：文章类来源才写（这一段只有假外框给） */
  article?: { title: string; summary: string; where?: string | null; generating?: boolean };
  /** 第 32 张加的：图文类来源才写（这一段只有假外框给） */
  note?: { title: string; cover?: { src: string; width: number; height: number }; count: number; likes?: number };
  /** 公众号这条线第 08 张加的：后台的图文（公众号的小绿书）不写 note，只写几张图 */
  note_count?: number;
  /** 第 33 张加的：视频、文件才写（这一段只有假外框给） */
  video?: { title: string; cover?: { src: string; width: number; height: number }; duration?: string; file?: { ext: string; size: string } };
  file?: { name: string; ext: string; size: string; pages?: number; summary?: string };
}

/** 后台只写 true、不是时不写的那种（视频文字、按意思搜的 updating）：写了是 { [key]: true }，没写是 {}，写了别的是 null（读不懂） */
export function onlyTrue<K extends string>(raw: Fields, key: K): Partial<Record<K, true>> | null {
  if (raw[key] == null) return {};
  return raw[key] === true ? ({ [key]: true } as Partial<Record<K, true>>) : null;
}

/** 读不懂的返回 null（外框那边写错了，不理它；外框对网页也是这样） */
export function parseIncoming(raw: unknown): Incoming | null {
  if (!isFields(raw)) return null;
  switch (raw.type) {
    case 'response':
      return isInteger(raw.id) && isInteger(raw.status) ? { type: 'response', id: raw.id, status: raw.status, body: raw.body } : null;
    case 'agent':
      if (typeof raw.online !== 'boolean') return null;
      if (raw.approval === true) return { type: 'agent', online: raw.online, approval: true };
      // 后台卡住不回话、外框正在叫它重来（待定 33）
      if (raw.restarting === true) return { type: 'agent', online: raw.online, restarting: true };
      return { type: 'agent', online: raw.online };
    case 'changed':
      if (raw.ids === null) return { type: 'changed', ids: null };
      return Array.isArray(raw.ids) && raw.ids.every(isInteger) ? { type: 'changed', ids: raw.ids } : null;
    case 'kb':
      // 带着号的照着分：有的页只管内容的号，拆解进度只管 j 开头的号；不是一串字的当没带
      return Array.isArray(raw.ids) && raw.ids.every((one) => typeof one === 'string') ? { type: 'kb', ids: raw.ids } : { type: 'kb' };
    case 'prompts':
      return Array.isArray(raw.ids) && raw.ids.every(isInteger) ? { type: 'prompts', ids: raw.ids } : null;
    case 'categories':
    case 'assistant':
      return { type: raw.type };
    case 'active':
      return typeof raw.active === 'boolean' ? { type: 'active', active: raw.active } : null;
    case 'command': {
      const name = COMMANDS.find((known) => known === raw.name);
      return name ? { type: 'command', name } : null;
    }
    case 'setup': {
      const library = parseOffer(raw.library);
      return library ? { type: 'setup', library } : null;
    }
    case 'show':
      return typeof raw.source === 'string' && isInteger(raw.item) && raw.item > 0 ? { type: 'show', source: raw.source, item: raw.item } : null;
    case 'adding':
      return parseAdding(raw);
    case 'added':
      return parseAdded(raw);
    default:
      return null;
  }
}

/** 后台回的一段 */
export function parsePage(body: unknown): Page | null {
  if (!isFields(body) || !isCount(body.start)) return null;
  const total = body.total === undefined || body.total === null ? null : isCount(body.total) ? body.total : undefined;
  const items = parseItems(body);
  return items && total !== undefined ? { items, start: body.start, total } : null;
}

/** 后台回的时间轴条数 */
export function parseCounts(body: unknown): Counts | null {
  if (!isFields(body) || !isCount(body.total) || !Array.isArray(body.counts) || !body.counts.every(isCount)) return null;
  const newest = body.newest === undefined || body.newest === null ? null : parseTime(body.newest);
  const oldest = body.oldest === undefined || body.oldest === null ? null : parseTime(body.oldest);
  // 一条都没有时两个时间都不写；有却读不懂，算整个读不懂
  if ((body.total > 0) !== (newest !== null && oldest !== null)) return null;
  return { total: body.total, newest, oldest, counts: body.counts };
}

/** 后台回的几条（按编号再要的、一段里的）；有一条读不懂就整个算读不懂（后台和网页的格式对不上了，别悄悄少几条） */
export function parseItems(body: unknown): Item[] | null {
  if (!isFields(body) || !Array.isArray(body.items)) return null;
  const items: Item[] = [];
  for (const raw of body.items) {
    const item = parseItem(raw);
    if (!item) return null;
    items.push(item);
  }
  return items;
}

function parseItem(raw: unknown): Item | null {
  if (!isFields(raw) || !isInteger(raw.id)) return null;
  const { source, url, author_handle, lead } = raw;
  if (typeof source !== 'string' || typeof url !== 'string' || typeof author_handle !== 'string' || typeof lead !== 'string') return null;
  const savedAt = parseTime(raw.saved_at);
  const publishedAt = parseTime(raw.published_at);
  if (!savedAt || !publishedAt) return null;
  // 旧后台不给的几样按没有读；给了却读不懂，整条算读不懂
  const authorName = raw.author_name === undefined ? author_handle : raw.author_name;
  const avatar = raw.avatar === undefined ? null : raw.avatar;
  const media = raw.media === undefined ? [] : parseMedia(raw.media);
  const stats = raw.stats === undefined || raw.stats === null ? null : parseStats(raw.stats);
  const needsCompletion = raw.needs_completion === undefined ? false : raw.needs_completion;
  const read = raw.read === undefined ? false : raw.read;
  const starred = raw.starred === undefined ? false : raw.starred;
  const categories = raw.categories === undefined ? [] : raw.categories;
  const authorId = raw.author_id === undefined ? '' : raw.author_id;
  const trashed = raw.trashed === undefined ? false : raw.trashed;
  const sourceId = raw.source_id;
  // 归档的原因认不得：照用户自己归的
  const archived = raw.archived === undefined ? undefined : raw.archived === 'unstarred' ? 'unstarred' : 'user';
  if (sourceId !== undefined && typeof sourceId !== 'string') return null;
  const translated = raw.translated === undefined ? false : raw.translated;
  const snippet = raw.snippet === undefined ? '' : raw.snippet;
  if (typeof authorId !== 'string' || typeof trashed !== 'boolean' || typeof translated !== 'boolean' || typeof snippet !== 'string') return null;
  if (typeof authorName !== 'string' || (avatar !== null && typeof avatar !== 'string') || !media || stats === undefined) return null;
  if (typeof needsCompletion !== 'boolean' || typeof read !== 'boolean' || typeof starred !== 'boolean') return null;
  // 分类的编号都从 1 起（后台的 categories.id）
  if (!Array.isArray(categories) || !categories.every((one) => isInteger(one) && one > 0)) return null;
  const { ai_categories: aiCategories = [], maybe_categories: maybeCategories = [], reasons = [] } = raw;
  if (![aiCategories, maybeCategories, reasons].every((ids) => Array.isArray(ids) && ids.every((one) => isInteger(one) && one > 0))) return null;
  const facts = cardFacts(raw, lead, media);
  if (!facts) return null;
  const { article, note, video, file } = facts;
  const item: Item = { id: raw.id, source, url, authorId, authorHandle: author_handle, authorName: authorName || author_handle, avatar, lead, media, stats, needsCompletion, read, starred, categories, trashed, savedAt, publishedAt };
  if ((aiCategories as number[]).length) item.aiCategories = aiCategories as number[];
  if ((maybeCategories as number[]).length) item.maybeCategories = maybeCategories as number[];
  if ((reasons as number[]).length) item.reasons = reasons as number[];
  return {
    ...item,
    ...(sourceId ? { sourceId } : {}), ...(archived ? { archived } : {}), ...(raw.withheld === true ? { withheld: true } : {}),
    ...(translated ? { translated: true as const } : {}), ...(snippet ? { snippet } : {}),
    ...(article ? { article } : {}), ...(note ? { note } : {}), ...(video ? { video } : {}), ...(file ? { file } : {}),
  };
}

/** 一条收在哪：false 在墙上，true 在废纸篓里，'archived' 归档了。列表要哪一种（PageQuery 的 trash）也这么写 */
export type Binned = boolean | 'archived';
export const binOf = (item: Pick<Item, 'trashed' | 'archived'>): Binned => (item.archived ? 'archived' : item.trashed);

const MEDIA_KINDS = ['image', 'clip', 'video'] as const;
// 后台用 0 表示不知道配图尺寸；负数、小数和不是数仍算读不懂。
const isSize = (value: unknown): value is number => isInteger(value) && value >= 0;

function parseMedia(value: unknown): Media[] | null {
  if (!Array.isArray(value)) return null;
  const media: Media[] = [];
  for (const raw of value) {
    if (!isFields(raw) || !isSize(raw.width) || !isSize(raw.height)) return null;
    const kind = MEDIA_KINDS.find((known) => known === raw.kind);
    const flags = [raw.gone, raw.moving].every((one) => one === undefined || typeof one === 'boolean');
    if (!kind || !flags || (raw.thumb !== null && typeof raw.thumb !== 'string')) return null;
    const [gone, moving] = [raw.gone === true && { gone: true as const }, raw.moving === true && { moving: true as const }];
    media.push({ kind, width: raw.width, height: raw.height, thumb: raw.thumb, ...gone, ...moving });
  }
  return media;
}

/** 读不懂是 undefined（null 是本来就没有） */
export function parseStats(value: unknown): Stats | undefined {
  if (!isFields(value)) return undefined;
  const one = (n: unknown) => (n === null || n === undefined ? null : isCount(n) ? n : undefined);
  const stats = { replies: one(value.replies), reposts: one(value.reposts), likes: one(value.likes), views: one(value.views) };
  if (Object.values(stats).some((n) => n === undefined)) return undefined;
  return stats as Stats;
}

export function parseTime(value: unknown): Date | null {
  if (typeof value !== 'string') return null;
  const at = new Date(value);
  return Number.isNaN(at.getTime()) ? null : at;
}

export function parseOffer(raw: unknown): LibraryOffer | null {
  if (!isFields(raw)) return null;
  const { path, shown, cloud } = raw;
  if (typeof path !== 'string' || !path.startsWith('/') || typeof shown !== 'string' || !shown) return null;
  if (cloud !== null && (typeof cloud !== 'string' || !cloud)) return null;
  return { path, shown, cloud };
}

/** 后台、外框出错时回的那句话（{"error": "…"}） */
export function errorText(body: unknown): string | null {
  return isFields(body) && typeof body.error === 'string' ? body.error : null;
}
