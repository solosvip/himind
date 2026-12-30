// 在知识库里找（后台那边是 KnowledgeFindMessages.swift，样例 app/Tests/Samples/knowledge/find.json）：主题、树上的说法、条目三串，各自最像的在最前。
import { directionRef } from './entry';
import { mark, ref } from './parts';
import { flag, list, maybe, oneOf, record, text, withDefault, type Read } from './reader';

const topic = record({
  id: text,
  name: text,
  /** 一句话；还没写的没有 */
  line: maybe(text),
  /** 挂在哪几层下面，从主干往下 */
  path: list(ref),
});
export type FoundTopic = Read<typeof topic>;

/** 不算数了的一句：不再是这样、换成了新的、当时就说错了；now 是现在看哪一句 */
const struck = record({
  state: oneOf('ended', 'changed', 'wrong'),
  until: maybe(text),
  why: text,
  now: maybe(record({ id: text, text, mark })),
  over: maybe(text),
});

/** 树上一句说法；它的主题不一定也在主题那一串里 */
const claim = record({ id: text, text, mark, topic: ref, struck: maybe(struck) });
export type FoundClaim = Read<typeof claim>;

const entry = record({ id: text, title: text, summary: text, direction: directionRef, topics: list(ref) });
export type FoundEntry = Read<typeof entry>;

export const found = record({
  topics: list(topic),
  claims: list(claim),
  entries: list(entry),
  /** 按含义那一路还没算（模型没起好）：这一份只按字，带 wait 再问一次 */
  thinking: withDefault(flag, false),
  /** 这一回只按了字：没开语义搜索，或者问的时候说了只按字 */
  wordsOnly: withDefault(flag, false),
  /** 最像的也说不准是不是，又没有哪一样整句写着它 */
  near: withDefault(flag, false),
  /** 内存不够，谁停下来让了路 */
  paused: maybe(text),
});
export type KnowledgeFound = Read<typeof found>;

export interface FindAsk {
  /** 模型还没起好就等它 */
  wait?: boolean;
  /** 只按字，不把模型叫起来 */
  words?: boolean;
}
