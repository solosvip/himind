// 一条收藏的原文，长在树上的几句标在字上（后台那边是 KnowledgeOriginalMessages.swift，样例 original）。
import { media } from './entry';
import { item, ref } from './parts';
import { count, flag, list, maybe, oneOf, record, text, withDefault, type Read } from './reader';
import { check } from './topic';

/** 他的那一句站不站得住：查出来差在哪的照那个写，别的照树上那一句的标记 */
export const standing = oneOf('confirmed', 'single', 'disputed', 'wrong', 'missing', 'outdated', 'opinion');
export type Standing = Read<typeof standing>;

/** 拆出来的一份；没查证过的没有总评。onTree：它的话都长在知识树上，没有自己的一页 */
const one = record({ id: text, title: text, summary: text, verdict: maybe(text), why: maybe(text), onTree: withDefault(flag, false) });

/** 在原文的第几段、第几个字到第几个字（从 0 数，和网页里的字串一样数） */
const place = record({ block: count, from: count, to: count });
export type OriginalPlace = Read<typeof place>;

const note = record({
  /** 树上的哪一句 */
  claim: text,
  entry: text,
  mark: standing,
  /** 他当时是怎么说的 */
  text,
  why: text,
  checked: list(check),
  topic: ref,
  /** 写在哪一面 */
  facet: text,
  /** 没写进正文：为什么 */
  unused: maybe(text),
  /** 当时的原话 */
  quotes: list(text),
  /** 现在在原文哪儿；原文没了、改得找不到了是空的 */
  at: list(place),
});
export type OriginalNote = Read<typeof note>;

export const original = record({
  item,
  /** 总评写在最前的那份排头 */
  entries: list(one),
  /** 一段一段：标题自己一段、前面带「# 」，代码块整块一段。彻底删掉的、读不出来的是 null */
  text: maybe(list(text)),
  /** 〔图 1〕〔视频 1〕的小图 */
  media: withDefault(list(media), []),
  notes: list(note),
});
export type Original = Read<typeof original>;
