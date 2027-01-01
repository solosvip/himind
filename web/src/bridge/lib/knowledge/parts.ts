// 知识库消息里几处都用的小件（后台那边是 KnowledgeParts.swift，样例在 app/Tests/Samples/knowledge/）。
// 号是一串不透明的字，生下来就定，改名、挪位置都不变；第一个字母只为人看着方便：
// d 方向、e 条目、c 条目附带的说法、n 主干到主题、f 方面、s 树上的说法、p 段、g 还缺的、w 待归类、r 一回。
import { count, list, maybe, number, oneOf, record, text, time, type Read } from './reader';

/** 一处：号和名字 */
export const ref = record({ id: text, name: text });
export type Ref = Read<typeof ref>;

/** 挨着另一页列的一处：short 是去掉了和那一页重的字以后的名字，没有重的没有 */
export const shortRef = record({ id: text, name: text, short: maybe(text) });
export type ShortRef = Read<typeof shortRef>;

/** 一处和它在树上的位置（上面几层的名字） */
const placed = { id: text, name: text, path: list(text) };
export const place = record(placed);
export type Place = Read<typeof place>;

/** 主干 › 分支 › 下级分支 › 主题 › 方面 */
export const level = oneOf('trunk', 'branch', 'twig', 'topic', 'facet');

/** 像树上哪一处。是主题的能直接归进去；是主干、分支的，只说明大概在哪一带，那儿还没有讲这件事的主题 */
export const nearby = record({ ...placed, kind: level });
export type Nearby = Read<typeof nearby>;

/** 是哪条收藏。彻底删掉的没有 id（点不开），作者、标题、网址还在 */
export const item = record({
  key: text,
  id: maybe(number),
  source: text,
  sourceId: text,
  author: text,
  title: text,
  savedAt: time,
  /** 原文哪天发的；原文没写日子的、彻底删掉的是 null */
  publishedAt: maybe(time),
  url: text,
  state: oneOf('here', 'trashed', 'archived', 'deleted'),
  /** 多少人看过、多少人存了：拆的那一刻记下的；平台没给的那样是 null */
  stats: maybe(record({ views: maybe(count), saves: maybe(count) })),
});
export type SourceItem = Read<typeof item>;

/** 原文里照抄的一句；外文的 zh 是中文意思。changed 是原文后来改了、还认得出（now 是现在的样子），missing 是原文里没有这句了 */
export const quote = record({ text, state: oneOf('found', 'changed', 'missing'), now: maybe(text), zh: maybe(text) });
export type Quote = Read<typeof quote>;

export const kind = oneOf('做法', '事实', '数据', '观点');
/** 说法的类别 */
export type ClaimKind = Read<typeof kind>;

export const mark = oneOf('confirmed', 'single', 'disputed', 'wrong', 'opinion');
/** 树上一句说法的标记：已证实、单一来源、有争议、有误、观点 */
export type ClaimMark = Read<typeof mark>;

/** 各种标记几句 */
export const marks = record({ confirmed: count, single: count, disputed: count, wrong: count, opinion: count });
export type ClaimMarks = Read<typeof marks>;

/** 这句话作者从哪知道的：亲历、作者说、转述 */
export const origin = oneOf('self', 'author', 'relayed');

/** 谁写的、谁改的 */
export const hand = oneOf('ai', 'user');
export type Hand = Read<typeof hand>;
