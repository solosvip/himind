// 来源名单（DESIGN.md「布局」，新原型的 来源.js）：收藏有哪些来源、在侧栏里的顺序、图标、各种叫法、列表长什么样，都只写在这一份里，
// 侧栏、列表、详情、⌘K、搜索都从这里读。侧栏只列收过东西的来源，顺序就是这份名单的顺序：
// 英文名的平台在上（X、Reddit、Instagram、YouTube、GitHub），中文名的在下（公众号、小绿书、小红书、抖音、哔哩哔哩），最后是视频、网页、文件。
// 接上数据的（live）：X、公众号（公众号这条线第 02 张，2026-12-06）、小绿书（第 19 张）、小红书（小红书这条线第 02 张，2026-12-16）、抖音（抖音这条线第 02 张，2026-12-17）、
// YouTube（YouTube这条线第 05 张，2026-12-17）、Reddit（Reddit这条线第 02 张，2026-12-17）、网页（网页这条线第 02 张，2026-12-21）、
// Instagram（Instagram这条线第 05 张，2026-12-25）；
// 别的照新原型先把页面写好、藏起来，只在检查里用编造数据看
// （docs/adr/0007，第 1 段第 31～34 张工单）。
// 以后接上一个来源＝把它的 live 改成 true，设置「收集」的「支持的网站」（settings 的 PluginTab）跟着加一行；
// 加一个平台＝在这里按上面的顺序加一行，再选它的列表长什么样（look）。
// 全部来源一起搜（搜索第 08 张）的结果页不是哪个来源，算一个「全部来源」（ALL_SOURCES）：不在侧栏里，列表用通用的一种（mixed）。
import type { IconName } from '../../icons';

/** 列表、详情长什么样：推文；文章（左边列表、右边阅读页）；图文（瀑布流）；视频（封面网格）；GitHub 项目（2:1 封面的一面墙）；文件（一行一个）；
 *  几种来源混在一起的通用列表（mixed，只有全部来源一起搜的结果页用：和推文、文章同一副骨架，详情照每条自己的来源） */
export type Look = 'tweet' | 'article' | 'gallery' | 'video' | 'project' | 'file' | 'mixed';

export interface Source {
  /** 编号，和后台的 source 字段一样 */
  id: string;
  /** 侧栏里写的名字 */
  name: string;
  icon: IconName;
  look: Look;
  /** 这一版接上数据了：没接的只在检查里露出来（外框说能看还没接的来源时，Shell.preview） */
  live: boolean;
  /** 一条叫什么（「全部推文」「全部文章」） */
  word: string;
  /** 侧栏里作者那一节的标题，写明是哪个来源的；没有作者的来源（自己拖进来的视频、文件）不写 */
  authorTitle?: string;
  /** 一个作者叫什么（「作者」；公众号叫「公众号」，网页按网站分叫「网站」）：「全部作者」「打开作者页」 */
  authorWord?: string;
  /** 「作者」其实是网站（网页）：头像的位置放网站图标，没有的放来源的图标；点开是存下来的原版，能切到正文（web-detail） */
  bySite?: boolean;
  /** 竖屏视频的平台（抖音）：封面竖着、列窄一些，播放区按 9:16（新原型 视频.js 的 tall） */
  tall?: boolean;
  /** 侧栏里自成一行，排在知识库底下，不进来源那几格（GitHub，2026-12-23 用户看小样定） */
  row?: boolean;
  /** 是本机的文件（自己拖进来的视频、图片、文件）：「在浏览器打开原文」换成「用默认程序打开」 */
  local?: boolean;
  /** 点开是存下来的原版（公众号，original-page 模块）：原版那么宽（detail-page-w）停在详情正中，窗口变窄时先缩列表保住它 */
  original?: boolean;
  /** 点开的详情要 detail-page-w 那么宽：窗口变窄时先缩列表（到 list-page-min-w）保住它（Reddit 帖子，问答台 cf88 用户选的「宽一点」；
   *  网页的原版，网页这条线第 03 张；公众号的原版是 original，照样这么分） */
  wide?: boolean;
  /** 图和视频的原地址几天就失效（Instagram这条线第 04 张，和后台 Source.expires 同一个意思）：默认就下载、不看总开关，
   *  不下载会怎样在设置里说清；没下载的过几天写「未下载，原地址已失效」 */
  expires?: true;
  /** 图默认就存到本机（GitHub这条线第 18 张，和后台 Source.keeps 同一个意思）：说明书里的图，项目删了、没有网络时照样能看；不看总开关 */
  keeps?: true;
  /** 还没收过的时候，空页面上告诉你怎么收进来 */
  how: string;
  /** 别的叫法、拼音，空格隔开：⌘K 里打这些也找得到它（第 19 张工单） */
  keys: string;
}

/** 至少有一个来源（打开时先到第一个） */
export const SOURCES: readonly [Source, ...Source[]] = [
  { id: 'x', name: 'X', icon: 'x', look: 'tweet', live: true, word: '推文', authorTitle: 'X 作者', authorWord: '作者', how: '在 X 上点推文下方的 himind 按钮，保存的推文会显示在此处。', keys: 'twitter tuite' },
  {
    id: 'reddit',
    name: 'Reddit',
    icon: 'reddit',
    look: 'article',
    live: true,
    word: '帖子',
    authorTitle: 'Reddit 作者',
    authorWord: '作者',
    wide: true,
    how: '在 Reddit 帖子下面点 himind 的保存按钮，保存的帖子会显示在此处。',
    keys: 'rd reddit',
  },
  {
    id: 'ins',
    name: 'Instagram',
    icon: 'instagram',
    look: 'gallery',
    live: true,
    expires: true,
    word: '帖子',
    authorTitle: 'Instagram 作者',
    authorWord: '作者',
    how: '在 Instagram 上点 himind 的保存按钮，保存的帖子会显示在此处。',
    keys: 'ins instagram ig',
  },
  {
    id: 'youtube',
    name: 'YouTube',
    icon: 'youtube',
    look: 'video',
    live: true,
    word: '视频',
    authorTitle: 'YouTube 作者',
    authorWord: '作者',
    how: '在 YouTube 上点 himind 的保存按钮，保存的视频会显示在此处。',
    keys: 'yt youtube',
  },
  // GitHub 项目（GitHub这条线）：一面封面墙，点开从右边出来（project-detail 模块）
  {
    id: 'github',
    name: 'GitHub',
    icon: 'github',
    look: 'project',
    live: true,
    keeps: true,
    row: true,
    word: '项目',
    authorTitle: 'GitHub 作者',
    authorWord: '作者',
    how: '在 GitHub 项目主页的右下角点 himind 圆钮，保存的项目会显示在此处。',
    keys: 'gh git github kaiyuan 开源',
  },
  {
    id: 'wechat',
    name: '公众号',
    icon: 'wechat',
    look: 'article',
    live: true,
    word: '文章',
    authorTitle: '公众号作者',
    authorWord: '公众号',
    original: true,
    how: '在公众号文章页点标题下方的 himind 按钮，保存的文章会显示在此处。',
    keys: 'gzh gongzhonghao wechat',
  },
  // 公众号的小绿书（公众号这条线第 19 张，2026-12-15 用户定）：单独一类，紧挨在公众号下面，和小红书一样的卡片墙；作者就是发它的公众号
  {
    id: 'wxnote',
    name: '小绿书',
    icon: 'wxnote',
    look: 'gallery',
    live: true,
    word: '小绿书',
    authorTitle: '小绿书作者',
    authorWord: '公众号',
    how: '在公众号的小绿书页面点正文下方的 himind 按钮，保存的小绿书会显示在此处。',
    keys: 'xls xiaolvshu wxnote',
  },
  {
    id: 'xhs',
    name: '小红书',
    icon: 'redbook',
    look: 'gallery',
    live: true,
    word: '笔记',
    authorTitle: '小红书作者',
    authorWord: '作者',
    how: '在小红书上点 himind 的保存按钮，保存的笔记会显示在此处。',
    keys: 'xhs xiaohongshu',
  },
  {
    id: 'douyin',
    name: '抖音',
    icon: 'douyin',
    look: 'video',
    live: true,
    tall: true,
    word: '视频',
    authorTitle: '抖音作者',
    authorWord: '作者',
    how: '在抖音网页版点 himind 的保存按钮，保存的视频会显示在此处。',
    keys: 'dy douyin tiktok',
  },
  {
    id: 'bili',
    name: '哔哩哔哩',
    icon: 'bilibili',
    look: 'video',
    live: true,
    // 视频、动态、专栏都在这一栏
    word: '内容',
    authorTitle: '哔哩哔哩作者',
    authorWord: '作者',
    how: '在哔哩哔哩点 himind 的保存按钮，保存的视频、动态和专栏会显示在此处。',
    keys: 'bl blbl bilibili b站',
  },
  {
    id: 'video',
    name: '视频',
    icon: 'video',
    look: 'video',
    live: true,
    word: '视频',
    local: true,
    how: '将视频文件拖到窗口任意位置，或使用菜单「文件 › 添加文件」，即可添加到此处。',
    keys: 'sp shipin video',
  },
  // 拖进来的图片（电脑上的文件第 02 张，docs/adr/0020）：图片墙，点开是图文那一页，没有作者
  {
    id: 'image',
    name: '图片',
    icon: 'image',
    look: 'gallery',
    live: true,
    word: '图片',
    local: true,
    how: '将图片拖到窗口任意位置，或使用菜单「文件 › 添加文件」，即可添加到此处。',
    keys: 'tp tupian image photo',
  },
  {
    id: 'web',
    name: '网页',
    icon: 'globe',
    look: 'article',
    live: true,
    word: '网页',
    authorTitle: '网站',
    authorWord: '网站',
    bySite: true,
    wide: true,
    how: '在网页右下角点 himind 圆钮，保存的网页会显示在此处。',
    keys: 'wy wangye web',
  },
  {
    id: 'file',
    name: '文件',
    icon: 'doc',
    look: 'file',
    live: true,
    word: '文件',
    local: true,
    how: '将 PDF、MD、Word、TXT 文件拖到窗口任意位置，或使用菜单「文件 › 添加文件」，即可添加到此处。',
    keys: 'wj wenjian file pdf md',
  },
];

export const sourceById = (id: string): Source | undefined => SOURCES.find((source) => source.id === id);

/** 全部来源一起搜的结果页（搜索第 08 张）：页面的 source 写它的 id；不在 SOURCES 里（侧栏不列、sourceById 找不到），要列表时不带来源 */
export const ALL_SOURCES: Source = { id: '全部来源', name: '全部来源', icon: 'search', look: 'mixed', live: true, word: '内容', how: '', keys: '' };

/** 问后台时写哪个来源：全部来源一起搜时不写（后台不认「全部来源」这个名字） */
export const askedSource = (id: string): string | undefined => (id === ALL_SOURCES.id ? undefined : id);

/** 这个来源的全部叫什么（「全部推文」）：侧栏那一行、列表工具栏的标题都用它 */
export const allTitle = (source: Source) => `全部${source.word}`;

/** 这个来源的作者目录叫什么（「全部作者」「全部公众号」）；没有作者的来源是 null */
export const directoryTitle = (source: Source) => (source.authorTitle ? `全部${source.authorWord ?? '作者'}` : null);

/** 在不在侧栏、⌘K、搜索里露出来：接上数据的，或者外框说能看还没接的（检查里的假外框） */
export const shownSource = (source: Source, preview: boolean) => source.live || preview;

/** 「O」那颗按钮写什么：推文叫原帖，GitHub 项目说去哪，别的叫原文；本机的文件是用默认程序打开 */
export function originalLabel(source: Source | undefined): string {
  if (source?.local) return '用默认程序打开';
  if (source?.look === 'project') return '在浏览器打开 GitHub';
  return source?.look === 'tweet' || !source ? '在浏览器打开原帖' : '在浏览器打开原文';
}
/** 那颗按钮的图标：本机的文件是文件夹，网上的是「往外开」 */
