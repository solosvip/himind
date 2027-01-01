// 一个主题的一页（后台那边是 KnowledgeTopicMessages.swift）。
import { directionRef, use } from './entry';
import { hand, item, kind, mark, marks, origin, quote, ref, shortRef } from './parts';
import { count, flag, list, maybe, number, oneOf, record, text, texts, time, withDefault, type Read } from './reader';

/** line 是收着时写的那一句：这一节讲了什么 */
export const facet = record({ id: text, name: text, updatedAt: time, line: maybe(text) });
export type Facet = Read<typeof facet>;

/** 撑着一句说法的一处：哪个条目里的哪一句 */
const support = record({
  claim: text,
  entry: text,
  title: text,
  /** 哪条收藏（key，这一页的 sources 里有） */
  item: text,
  /** 同一句、补充、相反 */
  relation: oneOf('same', 'adds', 'against'),
  text,
  from: maybe(origin),
  who: maybe(text),
  stake: maybe(text),
  quotes: list(quote),
  /** 查证下来，这句差在哪：有遗漏、有误、已过时。对得上的、没查过的是 null */
  fault: maybe(oneOf('missing', 'wrong', 'outdated')),
  note: maybe(text),
  /** 用户把这个条目移出知识库了 */
  removed: maybe(flag),
  /** 这个条目没有自己的一页，它的话都长在知识树上：要看它，看那条收藏的原文 */
  onTree: withDefault(flag, false),
  /** 他说的是原来那句，改成现在这样时跟过来的：不算撑着现在这句 */
  was: withDefault(flag, false),
});
export type Support = Read<typeof support>;

/** 查证时翻过的一处：says 是那一页怎么说的，quote 是页上的原话，on 是哪天 */
export const check = record({
  url: text,
  says: text,
  quote: maybe(text),
  on: text,
  /** 原始出处，还是第三方；叫什么。v0.4.829 以前查的没记，是 null */
  role: maybe(oneOf('origin', 'third')),
  name: maybe(text),
});
export type Check = Read<typeof check>;

/** 树上的一句说法 */
const claim = record({
  id: text,
  facet: text,
  kind,
  text,
  mark,
  why: text,
  supports: list(support),
  checked: list(check),
  editedFields: list(text),
  /** 用户改过的那几栏，AI 原来写的是什么 */
  ai: maybe(texts),
  /** 这句没写进正文：为什么（一句话） */
  unused: maybe(text),
  /** 在自己那一节里照一行写，不等 AI 写成正文 */
  row: withDefault(flag, false),
  /** 一行左边的小名字、右边的短句。整句改了、短句没跟着改的没有短句：写整句 */
  label: maybe(text),
  short: maybe(text),
  /** 只在什么条件下算数 */
  holds: maybe(text),
  /** 从哪天起、到哪天为止：2026-08-15、2026-08 */
  since: maybe(text),
  until: maybe(text),
  /** 现在说不准：为什么 */
  doubt: maybe(text),
  /** 用户自己定过的一句，后来有收藏说得不一样：为什么，新的是页上哪一句 */
  newer: maybe(record({ why: text, claim: maybe(text) })),
  /** 整份留着的（表、步骤、诗），原样看原文 */
  whole: withDefault(flag, false),
  /** 原来是哪几句（past 里有），新的在前 */
  was: withDefault(list(text), []),
  /** 还放在哪几页 */
  also: withDefault(list(ref), []),
});
export type Claim = Read<typeof claim>;

/** 不算数了的一句 */
const past = record({
  id: text,
  facet: text,
  label: maybe(text),
  text,
  short: maybe(text),
  mark,
  /** 不再是这样了、换成了新的、当时就说错了 */
  state: oneOf('ended', 'changed', 'wrong'),
  /** 到哪天为止 */
  until: maybe(text),
  why: text,
  /** 换成了哪一句，或者凭哪一句划掉的 */
  became: maybe(text),
  /** 哪条收藏一来，它就不算数了（key） */
  over: maybe(text),
  /** 当时是谁说的、哪天说的 */
  support: maybe(support),
  day: maybe(text),
});
export type Past = Read<typeof past>;

/** 时间线上的一条：哪天、发生了什么、讲的是页上哪几句、那天起不算数了的几句、谁说的 */
const moment = record({
  on: text,
  /** 不知道事情是哪天的，写的是发布的日子 */
  published: withDefault(flag, false),
  text,
  claims: list(text),
  olds: list(text),
  who: list(text),
  item: maybe(text),
});
export type Moment = Read<typeof moment>;

const paragraph = record({
  id: text,
  facet: maybe(text),
  by: hand,
  /** 标准 MD，[^s…] 放在那句说法撑着的话后面 */
  text,
  stale: maybe(flag),
  /** 用户改过的段：AI 原来写的是什么（自己添的段没有） */
  ai: maybe(texts),
});
export type Paragraph = Read<typeof paragraph>;

/** 相关资源里的一组：同一个拆解方向拆出来、能直接拿去用的几个条目 */
const uses = record({
  direction: directionRef,
  use,
  rows: list(record({
    id: text,
    title: text,
    summary: text,
    /** 当场能拿走的：能照着填的一段，或者一个网址 */
    take: maybe(record({ text: maybe(text), url: maybe(text) })),
  })),
});
export type Uses = Read<typeof uses>;

/** 用户和助手一起整理的一回（知识库第 42 张）：从哪条收藏开始，它是什么、写成了哪一种，为什么收、以后做什么事用它，自己写的一句，给了没选的，没写进来的几条和为什么 */
const together = record({
  turn: text,
  at: time,
  /** 开头的那条收藏（key）和它的题目 */
  item: text,
  title: text,
  /** 助手说它是什么内容；为用户点的那件事写成了哪一种（做法、对比……） */
  what: maybe(text),
  makes: maybe(text),
  /** advised：用户没动过，照推荐的来 */
  picked: list(record({ title: text, texts: list(text), advised: withDefault(flag, false) })),
  said: maybe(text),
  passed: withDefault(list(text), []),
  left: withDefault(list(record({ title: text, why: withDefault(text, '') })), []),
});

export const topic = record({
  id: text,
  name: text,
  line: maybe(text),
  items: count,
  written: flag,
  starred: flag,
  marks,
  updatedAt: time,
  path: list(ref),
  /** 归在哪几页下面，从上往下；自己下面又有哪几页 */
  above: withDefault(list(ref), []),
  below: withDefault(list(shortRef), []),
  /** 别的叫法 */
  aliases: withDefault(list(text), []),
  facets: list(facet),
  sources: list(item),
  voices: count,
  /** 其中查证过的，各能信多少 */
  verdicts: withDefault(list(record({ item: text, entry: text, text, why: text })), []),
  claims: list(claim),
  /** 以前写在这一页、现在不算数了的，新的在前 */
  past: withDefault(list(past), []),
  /** 这件事是怎么走到今天的，最近的在前 */
  timeline: withDefault(list(moment), []),
  paragraphs: list(paragraph),
  uses: withDefault(list(uses), []),
  gaps: list(record({ id: text, text, why: text })),
  related: list(record({ topic: ref, why: text, by: hand })),
  history: list(record({ turn: text, at: time, text })),
  /** 看中的是画面时，页上带着的原图：哪条收藏（key）的，film 是片子，指着就放 */
  shots: withDefault(list(record({ item: text, thumb: text, film: maybe(text), width: count, height: count })), []),
  /** 一起整理过的几回，新的在前 */
  together: withDefault(list(together), []),
  /** 收藏里又有哪几条和它有关，还没写进来（收藏的编号） */
  more: withDefault(list(number), []),
  editedFields: list(text),
  ai: maybe(texts),
  /** 上一次更新没写成的原因：正文照旧是上一版 */
  trouble: maybe(text),
});
export type Topic = Read<typeof topic>;
