// 假外框里的 GitHub 项目（GitHub这条线第 03 张）：?sources=all&projects=个数 时收着这么多个编造的项目，名字、作者、数字全是编的。
// 有封面的、画星图的混着；最后两个一个没有简介、一个是英文长简介和特别长的名字；每五个有一个没归类。
import type { Category } from '../categoryProtocol';
import { RELATED_PATH, type WireItem } from '../protocol';
import type { FakeReply } from './fakePages';
import { pause } from './pace';
import { face, picture } from './pictures';

/** 项目、它们那几个分类的编号从这里起 */
export const PROJECT_IDS = 15_000_001;
const CATEGORY_IDS = 500;

/** GitHub 自己的十二个分类（后台 StarterCategories.swift） */
const CATEGORIES = [
  ...['AI 与智能工具', '开发与编程', '设计与创作', '内容与媒体', '数据与分析', '自动化与效率'],
  ...['运维与部署', '安全与隐私', '学习与资源', 'SKILL', '提示词', '其他'],
];

type Row = readonly [name: string, owner: string, category: number, stars: number, language: string | null, cover: boolean, line: string];

const ROWS: readonly Row[] = [
  ['sitebloom', 'petalworks', 2, 18400, 'TypeScript', true, '粘一个网址，把网页复刻成能接着改的代码'],
  ['tidepool', 'shoreline-ai', 0, 24900, 'Python', true, '把网页、PDF 和笔记攒成一个能提问的本地知识库'],
  ['nightshift', 'lowlight-dev', 1, 9200, 'Go', true, '让几个 AI 编程助手轮流值夜班，早上来收代码'],
  ['lens-ocr', 'clearsight', 0, 31600, 'Python', true, '不联网认出图片和扫描件里的字，中文表格也认得准'],
  ['hanzi-kit', 'moyu-studio', 1, 2100, 'Rust', false, '一行命令给网页配好中文字体，只带用到的字'],
  ['reelcut', 'framewise', 3, 12800, 'Python', true, '把长视频自动剪成带字幕的竖屏短片'],
  ['promptbook', 'yubi-press', 10, 15300, null, true, '按场景翻的中文提示词手册，复制就能用'],
  ['paperfold', 'studio-nine', 2, 6700, 'TypeScript', true, '说一句话，排出能直接拿去印的海报和折页'],
  ['plotwise', 'figurelab', 4, 7900, 'Python', true, '说一句话，画出能放进论文的图表'],
  ['otter-sync', 'riverbed', 5, 4400, 'Rust', false, '两台电脑之间悄悄同步文件夹，不经过别人的云'],
  ['mica-ui', 'softglass', 2, 28700, 'TypeScript', true, '一套安静好看的网页组件，复制进项目就能用'],
  ['inkwell-tts', 'readaloud', 3, 17500, 'Python', true, '把文章念成像真人的有声书，在自己电脑上跑'],
  ['atlas-tiles', 'northmap', 4, 11200, 'Go', true, '把地图放在自己的服务器上，样式随便改'],
  ['keyring-cli', 'vaultsmith', 7, 3800, 'Rust', true, '在终端里管密码和密钥，每次改动都有记录'],
  ['agent-loom', 'warpweft', 0, 21300, 'TypeScript', true, '把几个 AI 的活编成一条流水线，谁先谁后一眼看清'],
  ['cloudnest', 'attic-labs', 6, 14100, 'Go', true, '把家里的旧电脑变成自己的网盘'],
  ['shader-garden', 'lumen-works', 2, 8800, 'GLSL', true, '上百个能直接拿去用的网页动效背景'],
  ['mosaic-grid', 'panelry', 4, 10400, 'TypeScript', true, '拖一拖就能搭的数据大屏，搭出来就好看'],
  ['quiet-rss', 'slowweb', 3, 5600, 'Swift', true, '安静的 RSS 阅读器，只留下你真想读的'],
  ['skill-press', 'inkstone', 9, 3200, 'Shell', false, '把常用做法写成 AI 技能包，一键装进各家工具'],
  ['csv-surgeon', 'tabular', 4, 1900, 'Rust', false, '几个 G 的表格不用打开，一行命令洗干净'],
  ['bookmark-attic', 'papertrail', 5, 2700, 'TypeScript', false, '浏览器书签自动存档，网页没了也翻得到'],
  ['pebble-works', 'pebble-lab', 11, 458, 'Fennel', false, ''],
  [
    'an-extremely-long-repository-name-for-testing-truncation', 'maple-lab', 1, 129_000, 'Jupyter Notebook', false,
    'A small, opinionated toolkit for building fast command-line tools, with batteries included and sensible defaults for every platform.',
  ],
];

/** 一轮有几个不一样的 */
export const PROJECT_KINDS = ROWS.length;

export function fakeProjects(count: number, now = new Date()): WireItem[] {
  return Array.from({ length: count }, (_, index) => {
    const [name, owner, category, stars, language, cover, line] = ROWS[index % ROWS.length]!;
    const round = Math.floor(index / ROWS.length);
    const id = PROJECT_IDS + index;
    const named = round ? `${name}-${round + 1}` : name;
    const at = new Date(now.getTime() - index * 41 * 3600_000).toISOString();
    return {
      id,
      source: 'github',
      source_id: String(910_000_000 + index * 7919),
      url: `https://github.com/${owner}/${named}`,
      author_id: String(7000 + (index % ROWS.length)),
      author_handle: owner,
      author_name: owner,
      avatar: face(index + 5),
      lead: named,
      article: { title: named, summary: line, where: language },
      stats: { replies: null, reposts: Math.round(stars / 12), likes: stars, views: null },
      media: cover ? [{ kind: 'image', width: 1280, height: 640, thumb: picture(id, 640, 320) }] : [],
      saved_at: at,
      published_at: at,
      read: index > 2,
      starred: index % 11 === 10,
      categories: index % 5 === 4 ? [] : [CATEGORY_IDS + category],
    };
  });
}

/** 哪几个相近（真的照算好的向量比）：一组里的互相列，最像的在前、最多四个；不在组里的没有相近的 */
const NEAR = [
  ['sitebloom', 'mica-ui', 'shader-garden', 'mosaic-grid', 'paperfold'],
  ['nightshift', 'agent-loom', 'skill-press'],
  ['otter-sync', 'cloudnest', 'bookmark-attic', 'atlas-tiles'],
  ['tidepool', 'lens-ocr'],
];

/** 相近的几个那条路：同一轮里的（名字后面的「-2」一样），废纸篓里的不列；不是这条路是 null */
export function answerRelated(url: URL, items: readonly WireItem[]): Promise<FakeReply> | null {
  if (url.pathname !== RELATED_PATH) return null;
  const projects = items.filter((item) => item.source === 'github' && !item.trashed);
  const own = projects.find((item) => item.id === Number(url.searchParams.get('id')));
  const [, name = '', round = ''] = /^(.*?)(-\d+)?$/.exec(own?.lead ?? '') ?? [];
  const near = NEAR.find((group) => group.includes(name))?.filter((one) => one !== name) ?? [];
  const found = near.flatMap((one) => projects.filter((item) => item.lead === one + round)).slice(0, 4);
  return pause('related').then(() => ({ status: 200, body: { items: found } }));
}

/** 收着项目时，GitHub 自己的那十二个分类也在 */
export const withProjectCategories = (categories: Category[]): Category[] => [
  ...categories,
  ...CATEGORIES.map((name, index) => {
    const icon = name === '内容与媒体' ? 'play' : null;
    return { id: CATEGORY_IDS + index, name, initials: '', icon, parent: null, source: 'github' };
  }),
];
