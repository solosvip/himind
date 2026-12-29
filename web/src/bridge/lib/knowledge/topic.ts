// 一个主题的一页（后台那边是 KnowledgeTopicMessages.swift）。
import { directionRef, use } from './entry';
import { hand, item, kind, mark, marks, origin, quote, ref } from './parts';
import { count, flag, list, maybe, oneOf, record, text, texts, time, withDefault, type Read } from './reader';

export const facet = record({ id: text, name: text, updatedAt: time });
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
});
export type Claim = Read<typeof claim>;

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
  facets: list(facet),
  sources: list(item),
  voices: count,
  /** 其中查证过的，各能信多少 */
  verdicts: withDefault(list(record({ item: text, entry: text, text, why: text })), []),
  claims: list(claim),
  paragraphs: list(paragraph),
  uses: withDefault(list(uses), []),
  gaps: list(record({ id: text, text, why: text })),
  related: list(record({ topic: ref, why: text, by: hand })),
  history: list(record({ turn: text, at: time, text })),
  editedFields: list(text),
  ai: maybe(texts),
  /** 上一次更新没写成的原因：正文照旧是上一版 */
  trouble: maybe(text),
});
export type Topic = Read<typeof topic>;
