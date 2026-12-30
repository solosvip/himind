// 树：全景、左栏、一层的页、一段一段的主题（后台那边是 KnowledgeTreeMessages.swift）。
import { level, marks, ref, shortRef } from './parts';
import { count, flag, lazy, list, maybe, oneOf, record, text, time, withDefault, type Read, type Reader } from './reader';

/** 主干、分支、下级分支里的一处。topics、items、updatedAt 是它底下全部加起来的 */
export const node = record({
  id: text,
  kind: level,
  name: text,
  /** 收什么、不收什么 */
  takes: maybe(text),
  excludes: maybe(text),
  topics: count,
  items: count,
  /** 底下的主题最近一次变是什么时候；还没有主题的没有 */
  updatedAt: maybe(time),
});
export type KnowledgeNode = Read<typeof node>;

export const topicBrief = record({ id: text, name: text, items: count, written: flag, updatedAt: time });
export type TopicBrief = Read<typeof topicBrief>;

/** 从哪几组点来、各几条：[第几组, 几条] */
const heapShare: Reader<readonly [number, number]> = (raw) => {
  const pair = list(count)(raw);
  return pair?.length === 2 ? [pair[0]!, pair[1]!] : undefined;
};

/** 树上的一个主题 */
export const treeTopic = record({ id: text, name: text, items: count, facets: count, written: flag, updatedAt: time, heaps: list(heapShare) });
export type TreeTopic = Read<typeof treeTopic>;

/** 整棵树里的一处，带着下一层 */
export interface TreeNode extends KnowledgeNode {
  readonly children: readonly TreeNode[];
  /** 直接挂在它底下的主题；主题太多时没有（null），只给数 */
  readonly topicList: readonly TreeTopic[] | null;
}
const treeNode: Reader<TreeNode> = (raw) => {
  const own = node(raw);
  const below = record({ children: maybe(list(lazy(() => treeNode))), list: maybe(list(treeTopic)) })(raw);
  return own && below && { ...own, children: below.children ?? [], topicList: below.list };
};

/** 收藏流到树上：先按存下的时间分成几组（最多八组），再看每组流到哪几个分支 */
export const river = record({
  grain: oneOf('week', 'month', 'quarter', 'half', 'year'),
  /** start 是这一组从哪天起（2026-12-07）；items 几条，loose 是其中还没上树的 */
  heaps: list(record({ start: text, items: count, loose: count })),
  /** node 是流到哪个分支；主题直接挂在主干上的写主干 */
  flows: list(record({ node: text, heap: count, items: count })),
});
export type River = Read<typeof river>;

export const tree = record({
  totals: record({ items: count, entries: count, topics: count, written: count, recent: count }),
  waiting: count,
  recent: list(topicBrief),
  trunks: list(treeNode),
  river,
});
export type KnowledgeTree = Read<typeof tree>;

/** 主题列表里的一行 */
export const topicRow = record({
  id: text,
  name: text,
  line: maybe(text),
  /** 归在它下面的几页，在一层的页上不另占一行 */
  below: withDefault(list(shortRef), []),
  items: count,
  written: flag,
  starred: flag,
  marks,
  /** 说不准的几句 */
  doubts: withDefault(count, 0),
  facets: list(record({ name: text, updatedAt: time })),
  updatedAt: time,
});
export type TopicRow = Read<typeof topicRow>;

export const branch = record({
  node,
  path: list(ref),
  /** node 是下一层的一处；直接挂在这一处底下的主题自成一组，node 是它自己 */
  groups: list(record({ node, topics: count, rows: list(topicRow) })),
});
export type KnowledgeBranch = Read<typeof branch>;

export const topics = record({ node, path: list(ref), total: count, offset: count, rows: list(topicRow) });
export type TopicPage = Read<typeof topics>;
