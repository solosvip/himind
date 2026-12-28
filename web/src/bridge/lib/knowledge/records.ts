// 待归类和最近更新（后台那边是 KnowledgeStore+Records.swift，样例 app/Tests/Samples/knowledge/ 的 waiting、recent）。
import { said } from './entry';
import { hand, item, nearby, place } from './parts';
import { count, flag, list, maybe, record, text, time, type Read, type Reader } from './reader';

/** 等着放的一句：说法本身，加上出自哪个条目、哪条收藏（item 是收藏的 key） */
const sentence: Reader<Read<typeof said> & { entry: { id: string; title: string }; item: string }> = (raw) => {
  const one = said(raw);
  const from = record({ entry: record({ id: text, title: text }), item: text })(raw);
  return one && from ? { ...one, ...from } : undefined;
};

/** 待归类的一项：几条收藏讲的同一件事，写着为什么没放 */
const cell = record({
  id: text,
  name: text,
  why: text,
  addedAt: time,
  sources: list(item),
  claims: list(sentence),
  /** 像树上哪几处 */
  near: list(nearby),
  /** 等着哪一根新主干 */
  trunk: maybe(text),
});
export type WaitingCell = Read<typeof cell>;

/** 提议新增的主干：用户点了「新增主干」才算 */
const trunk = record({ id: text, name: text, takes: text, excludes: text, why: text, rows: count, addedAt: time });
export type WaitingTrunk = Read<typeof trunk>;

export const waiting = record({ total: count, offset: count, trunks: list(trunk), rows: list(cell) });
export type Waiting = Read<typeof waiting>;

/** 这一回对一个主题做了什么；text 是写给人看的那一句 */
const step = record({ what: text, topic: place, text });
export type UpdateStep = Read<typeof step>;

/** 最近更新的一回：AI 归入的带着是哪条收藏，用户改的、AI 重新核对标记的没有 */
const update = record({
  id: text,
  at: time,
  by: hand,
  item: maybe(item),
  entry: maybe(record({ id: text, title: text })),
  canUndo: flag,
  undoneAt: maybe(time),
  did: list(step),
});
export type Update = Read<typeof update>;

export const recent = record({ total: count, offset: count, rows: list(update) });
export type Recent = Read<typeof recent>;
