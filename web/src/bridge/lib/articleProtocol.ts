// 公众号详情先问这一篇存下了什么（公众号这条线第 18 张；只在备份里的图，待定第 154 张；原版里的视频转到哪了，第 25 张）：
// 后台的 app/Sources/Shared/SavedArticle.swift。样例在 app/Tests/Samples/WindowMessages.json。
import { parseCovers, parseRedraw, type ProjectCoverChoice, type Redraw } from './coversProtocol';
import { parseDetailBackup, type DetailBackup } from './detailBackup';
import { parseProjectIntro, type ProjectIntro } from './projectIntro';
import { isFields } from './protocol';
import { parseTranscript, type Transcript } from './transcribeProtocol';
import { isWechatVideoId } from './wechatVideoProtocol';

export const ARTICLE_PATH = '/v1/items/article';

export interface SavedArticle {
  /** 存下了原版，读得出来 */
  original: boolean;
  /** 付费文章没买，只存了试读部分 */
  trial: boolean;
  /** 没有原版时的正文（内容.md 去掉开头那几行，图是窗口能读的地址）；公众号有原版的、正文也没有的是 null。普通网页有原版也带着，能来回切换 */
  text: string | null;
  /** 只在备份里的图（待定第 154 张）：原版里这几张换成替换图，上面一颗「从备份恢复」；都在本机、读不懂是 null（原版照旧画，只是没有这颗按钮） */
  backup: DetailBackup | null;
  /** 只在备份里、原版里写的是原地址的那几张（在 himind 里删了已下载的）：「图片」里的名字 → 原地址，原版里照它认出是哪一张；没有、读不懂是空的 */
  links: Record<string, string>;
  /** 原版里能转文字的视频（第 25 张），照 内容.md 的先后：信息表「视频文字」那一行照它画；没有、读不懂是空的（不出这一行，原版照旧画） */
  videos: ArticleVideo[];
  /** 普通网页才有（网页这条线第 02 张）：开头写的作者、发布时间，认没认出正文；别的来源、读不懂是 null */
  page: ArticlePageFacts | null;
  /** GitHub 的项目才有（GitHub这条线第 04 张）：详情上半截写的几样；这时 text 只有说明书。别的来源、读不懂是 null */
  project: ProjectPageFacts | null;
}

/** 一个 GitHub 项目自己写的几样，没写的是 null（名字、作者、简介、语言、星数在列表那一行里） */
export interface ProjectPageFacts {
  topics: string[];
  website: string | null;
  license: string | null;
  /** 已归档，作者不再维护 */
  archived: boolean;
  /** 中文介绍（第 06 张起）；还没有的是 null，照旧写原简介、话题 */
  intro: ProjectIntro | null;
  /** 从 HiGitHub 搬来的，说明书还没取到（第 06 张）：problem 是为什么取不到，还排着的是 null；有说明书、项目自己没写说明书的整个是 null */
  readme: { problem: string | null } | null;
  /** 中文介绍还没有、正在重新写时，写到哪了（第 08 张）；有介绍、没在重新写的是 null */
  introState: IntroState | null;
  /** AI 重写好、还没换上的那一份（第 13 张），自己改过的几样照现在的；没有是 null */
  draft: ProjectIntro | null;
  /** 能换的封面（第 09 张），原来的排第一；读不懂是空的（不出「更换封面」） */
  covers: ProjectCoverChoice[];
  /** 封面重做到哪了（第 09 张）；读不懂是 null（不出「重做封面」） */
  redraw: Redraw | null;
}

/** unset 没给「GitHub 项目介绍」选模型；idle 选了，这一个没排上（以前存的）；waiting 排着；failed 没写成，problem 写着为什么 */
export const INTRO_PHASES = ['unset', 'idle', 'waiting', 'failed'] as const;
export interface IntroState {
  phase: (typeof INTRO_PHASES)[number];
  problem: string | null;
}

/** 普通网页自己写的几样，没写的是 null（不编） */
export interface ArticlePageFacts {
  byline: string | null;
  published: Date | null;
  /** 没认出正文的，存的是整页看得见的字 */
  recognized: boolean;
  /** 原版上回为什么没存成（网页这条线第 03 张，后台的 PagePack.Problem）；存成了、没试过是 null */
  problem: string | null;
  /** 会动的网页从哪个地址放（网页这条线第 09 张）；不会动的、放不好的是 null，看定格的原版 */
  live: string | null;
}

/** 原版里的一段视频：转写、校对照文件名；点了文字稿里的时间，照视频编号在原版里找到那一段、从那一秒放 */
export interface ArticleVideo {
  /** 视频编号（wxv_…） */
  video: string;
  /** 视频/ 里的文件名 */
  file: string;
  /** 不止一段视频时是第几个；只有一段是 null */
  number: number | null;
  /** 转到哪了；没转过是 null */
  transcript: Transcript | null;
}

/** 一篇最多认这么多个原地址（再多当写错了，不认这一份） */
const MAX_LINKS = 1000;

function parseLinks(value: unknown): Record<string, string> {
  if (!isFields(value)) return {};
  const pairs = Object.entries(value);
  if (pairs.length > MAX_LINKS || pairs.some(([, url]) => typeof url !== 'string')) return {};
  return Object.fromEntries(pairs) as Record<string, string>;
}

/** 一篇最多认这么多段视频（再多当写错了） */
const MAX_VIDEOS = 200;

function parseVideo(raw: unknown): ArticleVideo | null {
  if (!isFields(raw) || typeof raw.video !== 'string' || !isWechatVideoId(raw.video) || typeof raw.file !== 'string' || !raw.file) return null;
  const number = raw.number ?? null;
  if (number !== null && !(Number.isInteger(number) && (number as number) > 0)) return null;
  // 没转过后台不写这一项
  const said = raw.transcript ?? null;
  const transcript = said === null ? null : parseTranscript(said);
  if (said !== null && transcript === null) return null;
  return { video: raw.video, file: raw.file, number: number as number | null, transcript };
}

/** 有一段读不懂整份不认（不出这一行，免得几段里漏一段、编号对不上） */
function parseVideos(value: unknown): ArticleVideo[] {
  if (!Array.isArray(value) || value.length > MAX_VIDEOS) return [];
  const videos = value.map(parseVideo);
  return videos.every((one) => one !== null) ? (videos as ArticleVideo[]) : [];
}

function parsePage(raw: unknown): ArticlePageFacts | null {
  if (!isFields(raw) || typeof raw.recognized !== 'boolean') return null;
  const at = typeof raw.published === 'string' ? new Date(raw.published) : null;
  return {
    byline: typeof raw.byline === 'string' && raw.byline ? raw.byline : null,
    published: at && !Number.isNaN(at.getTime()) ? at : null,
    recognized: raw.recognized,
    problem: typeof raw.problem === 'string' ? raw.problem : null,
    live: typeof raw.live === 'string' && raw.live.startsWith('himind-live://') ? raw.live : null,
  };
}

export function parseIntroState(raw: unknown): IntroState | null {
  const phase = isFields(raw) && INTRO_PHASES.find((one) => one === raw.phase);
  return phase ? { phase, problem: isFields(raw) && typeof raw.problem === 'string' && raw.problem ? raw.problem : null } : null;
}

function parseProject(raw: unknown): ProjectPageFacts | null {
  if (!isFields(raw) || typeof raw.archived !== 'boolean' || !Array.isArray(raw.topics)) return null;
  const said = (value: unknown) => (typeof value === 'string' && value ? value : null);
  return {
    topics: raw.topics.filter((one): one is string => typeof one === 'string' && one !== ''),
    website: said(raw.website),
    license: said(raw.license),
    archived: raw.archived,
    intro: parseProjectIntro(raw.intro),
    readme: isFields(raw.readme) ? { problem: said(raw.readme.problem) } : null,
    introState: parseIntroState(raw.intro_state),
    draft: parseProjectIntro(raw.draft),
    covers: parseCovers(raw.covers) ?? [],
    redraw: parseRedraw(raw.redraw),
  };
}

/** 没有的正文、都在本机时的备份、没有的原地址、没有的视频后台不写这一项 */
export function parseSavedArticle(body: unknown): SavedArticle | null {
  if (!isFields(body) || typeof body.original !== 'boolean' || typeof body.trial !== 'boolean') return null;
  const text = body.text ?? null;
  if (text !== null && typeof text !== 'string') return null;
  const backup = body.backup === undefined ? null : parseDetailBackup(body.backup);
  return {
    original: body.original,
    trial: body.trial,
    text,
    backup,
    links: backup ? parseLinks(body.links) : {},
    videos: parseVideos(body.videos),
    page: parsePage(body.page),
    project: parseProject(body.project),
  };
}
