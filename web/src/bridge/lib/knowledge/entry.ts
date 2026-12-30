// 知识库的条目：拆解方向、一个方向下的列表、一个条目的页（后台那边是 KnowledgeEntryMessages.swift，
// 样例 app/Tests/Samples/knowledge/ 的 directions、entries、entry）。
import { item, kind, origin, quote, ref } from './parts';
import { count, flag, list, maybe, oneOf, record, text, texts, time, withDefault, type Read, type Reader } from './reader';

/** 拆出来的主要拿来做什么：查、复制、读、挑、打开。列表照它排 */
export const use = oneOf('look', 'copy', 'read', 'pick', 'open');
export type EntryUse = Read<typeof use>;

export const directionRef = record({
  id: text,
  name: text,
  icon: text,
  /** 拆出来的都长在知识树上，没有自己的列表（自带的「知识点」） */
  onTree: withDefault(flag, false),
});
export type DirectionRef = Read<typeof directionRef>;

/** 选题写没写过：未写、已写、已过时。只由用户标，日子过了也不自动改 */
export const ideaState = oneOf('unwritten', 'written', 'passed');
export type IdeaState = Read<typeof ideaState>;

/** 要用户填的一格；还没填的没有 text */
const blank = record({ name: text, text: maybe(text) });

const direction = record({
  id: text,
  name: text,
  icon: text,
  /** 什么时候用、什么时候不用 */
  when: text,
  whenNot: maybe(text),
  use,
  /** 列表照哪一栏分组 */
  group: maybe(text),
  on: flag,
  /** 默认勾上 */
  preset: flag,
  /** 里面的说法沉淀到知识树上 */
  settles: flag,
  /** 拆出来的都长在知识树上，不单独列一页 */
  onTree: withDefault(flag, false),
  /** 窗口里的叫法，和 name 一样的不带（labelOf） */
  label: maybe(text),
  builtin: flag,
  /** 自带的说明改过了 */
  edited: maybe(flag),
  /** 说明的指纹 */
  version: text,
  /** 给 AI 的说明 */
  body: text,
  blanks: maybe(list(blank)),
  /** 拆出了几个条目，其中照旧说明拆的几个 */
  entries: count,
  outdated: count,
  /** 拿来挑的方向（选题）：未写、已写、已过时各几个 */
  ideas: maybe(record({ unwritten: count, written: count, passed: count })),
});
export type Direction = Read<typeof direction>;
/** words：词表，几个方向共用的几张单子 */
export const directions = record({
  directions: list(direction),
  words: list(record({ name: text, items: list(text) })),
  /** 开着「每存一条，自己读一遍」：说法直接从收藏读进知识树，长到知识树的那个方向存的时候不列 */
  studies: withDefault(flag, false),
});
export type Directions = Read<typeof directions>;

/** 只有一行字的短栏（用途、价格……） */
const field = record({ name: text, text });
export type Field = Read<typeof field>;

/** 秒数可以带小数 */
const seconds: Reader<number> = (raw) => (typeof raw === 'number' && Number.isFinite(raw) ? raw : undefined);

/** 能直接拿去用的那一份：一段字，或者一个网址 */
const take = record({ text: maybe(text), more: maybe(flag), url: maybe(text), seconds: maybe(seconds), cuts: maybe(list(seconds)) });
export type Take = Read<typeof take>;

/** 收藏里的一张图、一段视频，n 是第几张 */
export const media = record({ kind: oneOf('image', 'video'), n: count, thumb: maybe(text) });
export type Media = Read<typeof media>;

/** 一句说法到哪一步了：等着沉淀、长到树上了、在待归类、不沉淀 */
export const saidState = oneOf('pending', 'settled', 'waiting', 'skipped');
const brief = { id: text, text, kind, from: maybe(origin), who: maybe(text), state: saidState, topic: maybe(ref) };
const saidBrief = record(brief);
export type SaidBrief = Read<typeof saidBrief>;

const settled = record({ claim: text, relation: oneOf('same', 'adds', 'against') });
export const said = record({ ...brief, quotes: list(quote), settled: maybe(settled), waiting: maybe(text), why: maybe(text) });
export type Said = Read<typeof said>;

/** at 是哪天标的，url 是发出去的网址；due 是照时效写着的，最晚写到哪天（「2026-12-20」），late 是还没写、那天已经过了 */
const idea = record({ state: ideaState, at: maybe(time), url: maybe(text), due: maybe(text), late: maybe(flag) });
export type Idea = Read<typeof idea>;

/** 列表和条目页里每个样子都有的几样 */
const head = {
  id: text,
  title: text,
  summary: text,
  /** 利害关系：讲的东西是作者自己做的、在卖的 */
  stake: maybe(text),
  fields: list(field),
  take: maybe(take),
  cover: maybe(text),
  /** 封面的宽、高：图没到就先占好位子 */
  coverSize: maybe(list(count)),
  item,
  madeAt: time,
  updatedAt: time,
  edited: flag,
  starred: flag,
  /** 照旧说明拆的 */
  outdated: flag,
  topics: list(ref),
  /** 拿来挑的方向（选题）才有 */
  idea: maybe(idea),
};

const row = record({ ...head, claims: maybe(list(saidBrief)) });
export type EntryRow = Read<typeof row>;

const group = record({ name: text, entries: count });
export type EntryGroup = Read<typeof group>;
export const entries = record({ direction: directionRef, total: count, offset: count, groups: maybe(list(group)), rows: list(row) });
export type EntryList = Read<typeof entries>;

const sibling = record({ id: text, title: text, direction: directionRef });
export type Sibling = Read<typeof sibling>;
const near = record({ id: text, title: text, direction: directionRef, item });
export type Near = Read<typeof near>;

export const entry = record({
  ...head,
  direction: directionRef,
  /** 短栏以外的几栏，标准 MD，一栏一个「## 栏名」 */
  body: text,
  media: maybe(list(media)),
  quotes: list(quote),
  claims: list(said),
  made: record({ directionVersion: text, current: flag, model: text, at: time }),
  editedFields: list(text),
  ai: maybe(texts),
  siblings: list(sibling),
  near: list(near),
});
export type Entry = Read<typeof entry>;
