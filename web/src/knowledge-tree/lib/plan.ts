// 一棵树画成什么样的第一步：一根茎、一片叶子、一根线各代表什么。只看数据，不管摆在哪（摆在哪是 grow.ts）。
// 收得再多，一屏也只画六百来根线：先定一片叶子代表什么（grain），再定一根线代表几条收藏（per）。
//   facet   一根茎一个主题，一片叶子是它的一个方面：主题很少时才用
//   topic   一根茎一个分支，一片叶子一个主题
//   twig    一根茎一个分支，一片叶子一个下级分支：有的分支主题超过一打，或者主题太多、后台没逐个给
//   branch  一根主干一根茎，一片叶子一个分支：窗口窄得连分支的名字都写不下
import type { KnowledgeTree, River, TreeNode, TreeTopic } from '../../bridge';

export type Grain = 'facet' | 'topic' | 'twig' | 'branch';

/** 一屏最多几根线 */
export const MOST = 600;
/** 一根茎上主题超过一打，就换成一片叶子一个下级分支 */
const DOZEN = 12;
/** 主题超过这么多，一根茎一个主题一定摆不下，不用试 */
const FEW_TOPICS = 60;

/** 点了去哪：一个主题，或者主干、分支、下级分支那一页 */
export interface Target {
  kind: 'topic' | 'node';
  id: string;
}

export interface PlanLine {
  key: string;
  /** 从土里哪一组点长出来；NO_HEAP 是一条收藏都不剩的主题，从树干起 */
  heap: number;
  /** 最近更新的那几根，画成绿的 */
  fresh: boolean;
}

export interface PlanLeaf {
  key: string;
  target: Target;
  name: string;
  /** 有多大（0 到 1） */
  size: number;
  updatedAt: string;
  fresh: boolean;
  /** 它归谁：从细到粗，走动时照它接（strands 的 kin） */
  kin: readonly string[];
  lines: readonly PlanLine[];
}

/** 一根茎底下一共几个什么：没画成叶子的也算（一根茎顶多画一打），小卡、读屏说的数照它，不数叶子 */
export interface Holds {
  what: Grain;
  count: number;
}

export interface PlanStem {
  key: string;
  target: Target;
  name: string;
  /** 写在它上头的名字；空的是主干自己：主干的名字另写 */
  title: string;
  /** 主干下面一个分支都没有，整根只有这一枝：主干的名字写在它顶上（arrange.ts） */
  bare: boolean;
  /** 第几根主干、那根主干里第几个分支 */
  trunk: number;
  branch: number;
  /** 一根茎就是一个主题 */
  single: boolean;
  holds: Holds;
  leaves: readonly PlanLeaf[];
}

export interface Plan {
  grain: Grain;
  /** 一根线代表几条收藏 */
  per: number;
  trunks: readonly { id: string; name: string }[];
  stems: readonly PlanStem[];
  /** 最近更新的太多，只亮了更新最多的那些 */
  capped: boolean;
}

export const NO_HEAP = -1;

// ————— 一根线代表几条 —————
const NICE = [1, 2, 5, 10, 20, 50, 100, 200, 500, 1000, 2000, 5000, 10000];

/** n 条画几根：有就至少一根 */
export const linesFor = (n: number, per: number) => (n > 0 ? Math.max(1, Math.round(n / per)) : 0);

/** 每份多少照比例、至少一根，加起来不超过 most 根，一根该代表几条 */
export const scaleFor = (sizes: readonly number[], most = MOST) =>
  NICE.find((per) => sizes.reduce((sum, n) => sum + linesFor(n, per), 0) <= most) ?? NICE.at(-1)!;

type Share = readonly [heap: number, items: number];

/** 从几组里匀着挑出 lines 根，各从哪一组来（老的在前）。at 是从每一段的哪儿挑起：每片叶子不一样，合起来才照得出哪段日子收得多 */
export function pickHeaps(shares: readonly Share[], lines: number, at = 0.5): number[] {
  const total = shares.reduce((sum, [, items]) => sum + items, 0);
  if (!total || lines <= 0) return [];
  const out: number[] = [];
  let share = 0;
  let passed = shares[0]![1];
  for (let i = 0; i < lines; i++) {
    const place = Math.min(total - 1, Math.floor(((i + at) * total) / lines));
    while (place >= passed) passed += shares[++share]![1];
    out.push(shares[share]![0]);
  }
  return out;
}

/** 几个主题的几组并成一份 */
const joined = (parts: readonly (readonly Share[])[]): Share[] => {
  const by = new Map<number, number>();
  for (const part of parts) for (const [heap, items] of part) by.set(heap, (by.get(heap) ?? 0) + items);
  return [...by].sort((a, b) => a[0] - b[0]);
};

// ————— 每种画法的茎和叶子 —————
interface Draft extends Omit<PlanLeaf, 'size' | 'fresh' | 'lines'> {
  shares: readonly Share[];
  /** 几条收藏：画几根线照它 */
  items: number;
  /** 叶子多大照它 */
  weight: number;
}
interface DraftStem extends Omit<PlanStem, 'leaves'> {
  leaves: Draft[];
}

const toNode = (node: { id: string }): Target => ({ kind: 'node', id: node.id });
const toTopic = (topic: { id: string }): Target => ({ kind: 'topic', id: topic.id });
/** 分支直接挂着的主题和各个下级分支里的主题 */
const topicsIn = (node: TreeNode): TreeTopic[] => [...(node.topicList ?? []), ...node.children.flatMap(topicsIn)];
const kinOf = (...levels: (string | undefined)[]) => levels.filter((id): id is string => id !== undefined);

const topicLeaf = (topic: TreeTopic, kin: readonly string[]): Draft => ({
  key: topic.id,
  target: toTopic(topic),
  name: topic.name,
  updatedAt: topic.updatedAt,
  kin: [topic.id, ...kin],
  shares: topic.heaps,
  items: topic.items,
  weight: topic.items,
});

/** 一根主干底下有主题的几个分支；直接挂在主干上的主题自成一份（后台没逐个给时照它说的数算，不然整根主干不见了） */
function branchesOf(trunk: TreeNode): { node: TreeNode; direct: boolean }[] {
  const own = trunk.children.filter((node) => node.topics > 0).map((node) => ({ node, direct: false }));
  const loose = trunk.topicList?.length ?? trunk.topics - own.reduce((sum, { node }) => sum + node.topics, 0);
  return loose > 0 ? [...own, { node: { ...trunk, topics: loose, children: [] }, direct: true }] : own;
}

/** 下面一个分支都没有的主干：只有直接挂着的那一份 */
const isBare = (branches: readonly { direct: boolean }[]) => branches.length === 1 && branches[0]!.direct;

function stemsOf(tree: KnowledgeTree, grain: Grain, flows: ReadonlyMap<string, Share[]>): DraftStem[] {
  return tree.trunks.flatMap((trunk, trunkAt): DraftStem[] => {
    const branches = branchesOf(trunk), bare = isBare(branches);
    const at = { trunk: trunkAt, branch: 0 };
    if (grain === 'branch') {
      const leaves = branches.map(({ node }): Draft => wholeLeaf(node, [trunk.id], flows));
      const holds: Holds = bare ? { what: 'topic', count: trunk.topics } : { what: 'branch', count: branches.filter(({ direct }) => !direct).length };
      const { name } = trunk;
      return leaves.length ? [{ key: `stem:${trunk.id}`, target: toNode(trunk), name, title: '', bare, single: false, holds, ...at, leaves }] : [];
    }
    return branches.flatMap(({ node, direct }, branch): DraftStem[] => {
      const kin = direct ? [trunk.id] : [node.id, trunk.id];
      if (grain === 'facet') return topicsIn(node).map((topic) => facetStem(topic, kin, { trunk: trunkAt, branch }));
      const byTwig = grain === 'twig' && node.children.length > 0;
      const leaves = byTwig ? twigLeaves(node, kin, flows.get(node.id) ?? []) : topicLeaves(node, kin, flows);
      const holds: Holds = byTwig
        ? { what: 'twig', count: node.children.filter((twig) => twig.topics > 0).length }
        : { what: 'topic', count: topicsIn(node).length || node.topics };
      const name = direct && !bare ? '其他' : node.name;
      return [{ key: node.id, target: toNode(node), name, title: bare ? '' : name, bare, single: false, holds, trunk: trunkAt, branch, leaves }];
    });
  });
}

const nodeLeaf = (node: TreeNode, kin: readonly string[], shares: readonly Share[], items = node.items): Draft => ({
  key: node.id,
  target: toNode(node),
  name: node.name,
  updatedAt: node.updatedAt ?? '',
  kin: [node.id, ...kin],
  shares,
  items,
  weight: node.topics,
});

/** 一处整个算一片叶子：几条收藏照流到它那儿的数（主干自己的 items 连着下面各分支的，直接挂着的没那么多） */
const wholeLeaf = (node: TreeNode, kin: readonly string[], flows: ReadonlyMap<string, Share[]>): Draft => {
  const flow = flows.get(node.id) ?? [];
  return nodeLeaf(node, kin, flow, flow.reduce((sum, [, items]) => sum + items, 0) || node.items);
};

/** 一片叶子一个下级分支；没分到哪个下级分支里的主题合成一片，点了去这个分支 */
function twigLeaves(node: TreeNode, kin: readonly string[], flow: readonly Share[]): Draft[] {
  const leaves = node.children
    .filter((twig) => twig.topics > 0)
    .map((twig) => nodeLeaf(twig, kin, twig.topicList ? joined(topicsIn(twig).map((topic) => topic.heaps)) : flow));
  const rest = node.topics - node.children.reduce((sum, twig) => sum + twig.topics, 0);
  if (rest <= 0) return leaves;
  const own = node.topicList ?? [];
  const items = own.length ? own.reduce((sum, topic) => sum + topic.items, 0) : rest;
  const shares = own.length ? joined(own.map((topic) => topic.heaps)) : flow;
  return [...leaves, { ...nodeLeaf(node, kin.slice(1), shares, items), key: `rest:${node.id}`, name: '其他', weight: rest }];
}

/** 一片叶子一个主题；比一打还多就留最近更新的一打。后台没逐个给主题时，整个分支一片叶子 */
function topicLeaves(node: TreeNode, kin: readonly string[], flows: ReadonlyMap<string, Share[]>): Draft[] {
  const topics = topicsIn(node);
  if (!topics.length) return [wholeLeaf(node, kin.slice(1), flows)];
  const kept = topics.length > DOZEN ? new Set([...topics].sort((a, b) => b.updatedAt.localeCompare(a.updatedAt)).slice(0, DOZEN)) : null;
  const twigOf = new Map(node.children.flatMap((twig) => topicsIn(twig).map((topic) => [topic, twig.id] as const)));
  return topics.filter((topic) => !kept || kept.has(topic)).map((topic) => topicLeaf(topic, kinOf(twigOf.get(topic), ...kin)));
}

/** 一根茎一个主题，一片叶子一个方面：线照旧一条收藏一根，轮着分给每一片。收藏比方面少，就给最顶上那几片，线顺着茎上去，底下几片长在茎上 */
function facetStem(topic: TreeTopic, kin: readonly string[], at: { trunk: number; branch: number }): DraftStem {
  const many = Math.max(1, topic.facets);
  const heaps = pickHeaps(topic.heaps, topic.items);
  const from = Math.max(0, many - heaps.length);
  const leaves = Array.from({ length: many }, (_, i): Draft => {
    const mine = heaps.filter((_heap, line) => from + (line % many) === i).map((heap): Share => [heap, 1]);
    return { ...topicLeaf(topic, kin), key: `${topic.id}/${i}`, shares: joined([mine]), items: mine.length, weight: 3 };
  });
  const { id, name } = topic;
  return { key: id, target: toTopic(topic), name, title: name, bare: false, single: true, holds: { what: 'facet', count: many }, ...at, leaves };
}

/**
 * 一条收藏都不剩的主题还在树上，补一根从树干起的线：一片叶子就是一个主题的，各补各的；一根茎才是一个主题的，整根都没有线才补，补在最顶上
 */
const orphan = ({ single, leaves }: DraftStem, at: number) => !single || (at === leaves.length - 1 && leaves.every((leaf) => !leaf.items));

// ————— 最近更新 —————
/** 最近更新的里头，最多亮这么多片：收得多了天天有一半在更新，全亮成绿的就等于没亮 */
const mostFresh = (leaves: number) => Math.max(16, Math.round(leaves * 0.1));

const inHeap = (shares: readonly Share[], heap: number) => shares.find(([at]) => at === heap)?.[1] ?? 0;

/** 哪几种画法值得试，从细到粗；前面的摆不下就用后面的（grow.ts）。每根主干都没有分支时，换成一片叶子一个分支也省不出地方，不试 */
export function grainsFor(tree: KnowledgeTree): Grain[] {
  const all = tree.trunks.map(branchesOf).filter((branches) => branches.length > 0);
  const listed = all.every((branches) => branches.every(({ node }) => topicsIn(node).length > 0));
  const crowded = tree.trunks.some((trunk) => trunk.children.some((node) => node.topics > DOZEN && node.children.length > 0));
  const last: Grain[] = all.length > 0 && all.every(isBare) ? [] : ['branch'];
  if (!listed || crowded) return ['twig', ...last];
  return tree.totals.topics > FEW_TOPICS ? ['topic', ...last] : ['facet', 'topic', ...last];
}

const flowsOf = (river: River) => {
  const by = new Map<string, Share[]>();
  for (const { node, heap, items } of river.flows) by.set(node, [...(by.get(node) ?? []), [heap, items]]);
  for (const shares of by.values()) shares.sort((a, b) => a[0] - b[0]);
  return by;
};

/** since 是从什么时候起算「最近更新」 */
export function planOf(tree: KnowledgeTree, grain: Grain, since: string): Plan {
  const drafts = stemsOf(tree, grain, flowsOf(tree.river));
  const leaves = drafts.flatMap((stem) => stem.leaves);
  const per = scaleFor(leaves.map((leaf) => leaf.items));
  const biggest = Math.max(1, ...leaves.map((leaf) => leaf.weight));
  const newest = tree.river.heaps.length - 1;

  const recent = leaves.filter((leaf) => leaf.updatedAt >= since);
  const cap = mostFresh(leaves.length);
  const capped = recent.length > cap;
  const fresh = new Set(
    [...recent]
      .sort((a, b) => inHeap(b.shares, newest) - inHeap(a.shares, newest) || b.updatedAt.localeCompare(a.updatedAt))
      .slice(0, cap)
      .map((leaf) => leaf.key),
  );

  let index = 0;
  const finish = ({ shares, items, weight, ...leaf }: Draft, alone: boolean): PlanLeaf => {
    const lines = pickHeaps(shares, linesFor(items, per), per === 1 ? 0.5 : (index * 0.618 + 0.5) % 1);
    index += 1;
    const isFresh = fresh.has(leaf.key);
    // 最近更新的叶子，最新那一组来的线是绿的；一组是一个月以上的，只亮一根
    const newLines = isFresh && inHeap(shares, newest) > 0 ? (tree.river.grain === 'week' ? linesFor(inHeap(shares, newest), per) : 1) : 0;
    for (let i = 0; i < Math.min(newLines, lines.length); i++) lines[lines.length - 1 - i] = newest;
    if (!lines.length && alone) lines.push(NO_HEAP);
    return {
      ...leaf,
      fresh: isFresh,
      size: per === 1 && grain !== 'twig' && grain !== 'branch' ? Math.min(1, Math.max(2, weight) / 5) : Math.sqrt(weight / biggest),
      lines: lines.map((heap, i) => ({ key: `${leaf.key}|${i}`, heap, fresh: i >= lines.length - newLines })),
    };
  };
  return {
    grain,
    per,
    trunks: tree.trunks.map(({ id, name }) => ({ id, name })),
    stems: drafts.map((stem) => ({ ...stem, leaves: stem.leaves.map((leaf, i) => finish(leaf, orphan(stem, i))) })),
    capped,
  };
}
