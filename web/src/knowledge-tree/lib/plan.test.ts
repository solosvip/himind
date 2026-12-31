import { describe, expect, it } from 'vitest';
import type { KnowledgeTree, TreeTopic } from '../../bridge';
import { grainsFor, linesFor, MOST, NO_HEAP, pickHeaps, planOf, scaleFor, type Plan } from './plan';
import { SINCE, testTree } from './testTree';

const lines = (plan: Plan) => plan.stems.flatMap((stem) => stem.leaves.flatMap((leaf) => leaf.lines));
const leaves = (plan: Plan) => plan.stems.flatMap((stem) => stem.leaves);

const small = testTree({ trunks: [2, 1], topics: [2, 1, 3], items: 4 });
const middle = testTree({ trunks: [5, 6, 5, 6, 5, 4, 3, 2], topics: [1, 2, 3, 2, 1, 4, 2, 1], items: 9 });
const large = testTree({ trunks: [5, 6, 5, 6, 5, 4, 3, 2], topics: [160, 240], twigs: 6, items: 9, unlisted: true });
/** 没有分支，主题直接挂在主干上 */
const direct = testTree({ trunks: [17, 9, 1, 40], direct: true });
/** 小的那棵，头一个主题换成这样 */
const withFirst = (topic: Partial<TreeTopic>): KnowledgeTree => {
  const tree = structuredClone(small);
  Object.assign(tree.trunks[0]!.children[0]!.topicList![0]!, topic);
  return tree;
};

describe('一根线代表几条收藏', () => {
  it('少的时候一条一根，多了自己换成 2、5、10……，一屏不超过六百来根', () => {
    expect(scaleFor([10, 20])).toBe(1);
    expect(scaleFor([700, 300])).toBe(2);
    expect(scaleFor(Array.from({ length: 36 }, () => 900))).toBe(100);
  });
  it('有一条就有一根，不会因为少就不画', () => {
    expect(linesFor(1, 100)).toBe(1);
    expect(linesFor(0, 100)).toBe(0);
  });
  it('多大的树都在上限里头：每片叶子至少一根，加起来还是六百来根', () => {
    for (const [tree, grain] of [[middle, 'topic'], [large, 'twig']] as const) {
      const plan = planOf(tree, grain, SINCE);
      expect(lines(plan).length).toBeLessThanOrEqual(MOST);
      expect(leaves(plan).every((leaf) => leaf.lines.length > 0)).toBe(true);
    }
  });
  it('一根茎一个主题：几条收藏就几根，不照有几个方面补（防：一条收藏讲了五个方面，画出五根线，和「一根线 = 一条收藏」对不上）', () => {
    const topics = small.trunks.flatMap((trunk) => trunk.children.flatMap((branch) => branch.topicList!));
    const plan = planOf(small, 'facet', SINCE);
    expect(plan.stems.map((stem) => stem.leaves.flatMap((leaf) => leaf.lines).length)).toEqual(topics.map((topic) => topic.items));
  });
  it.each([
    { items: 1, heaps: [[2, 1]], facets: 5, held: [0, 0, 0, 0, 1] },
    { items: 2, heaps: [[0, 1], [2, 1]], facets: 3, held: [0, 1, 1] },
    { items: 5, heaps: [[0, 2], [2, 3]], facets: 3, held: [2, 2, 1] },
  ] as const)('$items 条收藏、$facets 个方面：收藏少时线给最顶上几片，顺着茎上去（防：线停在半截，上面的叶子悬空）', ({ held, ...topic }) => {
    const [stem] = planOf(withFirst(topic), 'facet', SINCE).stems;
    expect(stem!.leaves.map((leaf) => leaf.lines.length)).toEqual(held);
  });
});

describe('从几组点里挑几根出来画', () => {
  it('老的在前；哪组多，挑出来的也多', () => {
    expect(pickHeaps([[0, 2], [3, 6]], 4)).toEqual([0, 3, 3, 3]);
    expect(pickHeaps([[0, 1], [1, 1], [2, 1]], 3)).toEqual([0, 1, 2]);
  });
  it('一条收藏都没有就一根也不挑', () => {
    expect(pickHeaps([], 3)).toEqual([]);
  });
});

describe('一根茎、一片叶子代表什么', () => {
  it('主题很少：先试一根茎一个主题，放不下再收起来', () => {
    expect(grainsFor(small)).toEqual(['facet', 'topic', 'branch']);
    const plan = planOf(small, 'facet', SINCE);
    expect(plan.stems).toHaveLength(small.totals.topics);
    expect(plan.stems.every((stem) => stem.single && stem.target.kind === 'topic')).toBe(true);
  });
  it('几十个主题：一根茎一个分支，一片叶子一个主题，一个不落', () => {
    expect(grainsFor(middle)[0]).toBe('topic');
    const plan = planOf(middle, 'topic', SINCE);
    expect(plan.stems).toHaveLength(36);
    expect(leaves(plan)).toHaveLength(middle.totals.topics);
    expect(new Set(leaves(plan).map((leaf) => leaf.key)).size).toBe(middle.totals.topics);
  });
  it('几千个主题：一片叶子一个下级分支', () => {
    expect(grainsFor(large)).toEqual(['twig', 'branch']);
    const plan = planOf(large, 'twig', SINCE);
    expect(leaves(plan)).toHaveLength(36 * 6);
    expect(leaves(plan)[0]!.target.kind).toBe('node');
  });
  it('窗口很窄：一根主干一根茎，一片叶子一个分支', () => {
    const plan = planOf(middle, 'branch', SINCE);
    expect(plan.stems).toHaveLength(8);
    expect(leaves(plan)).toHaveLength(36);
  });
  it('点一片叶子去它自己那一页', () => {
    const [stem] = planOf(middle, 'topic', SINCE).stems;
    expect(stem!.target).toEqual({ kind: 'node', id: middle.trunks[0]!.children[0]!.id });
    expect(stem!.leaves[0]!.target).toEqual({ kind: 'topic', id: middle.trunks[0]!.children[0]!.topicList![0]!.id });
  });
});

describe('下面一个分支都没有的主干', () => {
  it('只有一枝，它就是主干：写主干的名字，不叫「其他」（防：头一回自己长出来的树，每一枝上都写着「其他」）', () => {
    const { stems } = planOf(direct, 'topic', SINCE);
    expect(stems.map(({ name, title, bare }) => ({ name, title, bare }))).toEqual(direct.trunks.map(({ name }) => ({ name, title: '', bare: true })));
    expect(stems.map((stem) => stem.holds)).toEqual([17, 9, 1, 40].map((count) => ({ what: 'topic', count })));
    expect(stems.map((stem) => stem.leaves.length)).toEqual([12, 9, 1, 12]);
  });
  it('整棵树都这样：不换成一片叶子一个分支，省不出地方；主题少的照旧先试一根茎一个主题', () => {
    expect(grainsFor(direct)).toEqual(['topic']);
    expect(grainsFor(testTree({ trunks: [2, 1], direct: true }))).toEqual(['facet', 'topic']);
  });
  it('主题太多、后台不逐个给：每根主干照样在，几条收藏照流到它那儿的数（防：没有分支的主干整根从树上消失）', () => {
    const many = testTree({ trunks: [300, 120, 1], direct: true, unlisted: true });
    expect(grainsFor(many)).toEqual(['twig']);
    const plan = planOf(many, 'twig', SINCE);
    expect(plan.stems.map((stem) => [stem.leaves.length, stem.holds])).toEqual([300, 120, 1].map((count) => [1, { what: 'topic', count }]));
    expect(leaves(plan).every((leaf) => leaf.lines.length > 0)).toBe(true);
  });
  it('和有分支的混着：只有它写在枝上，别的照旧；一根主干一根茎时，数的也是主题', () => {
    const mixed = { ...small, trunks: [...small.trunks, direct.trunks[2]!] };
    expect(planOf(mixed, 'topic', SINCE).stems.map((stem) => stem.bare)).toEqual([false, false, false, true]);
    expect(grainsFor(mixed)).toEqual(['facet', 'topic', 'branch']);
    expect(planOf(mixed, 'branch', SINCE).stems.map(({ bare, holds }) => [bare, holds])).toEqual([
      [false, { what: 'branch', count: 2 }], [false, { what: 'branch', count: 1 }], [true, { what: 'topic', count: 1 }],
    ]);
  });
});

describe('一根茎底下一共几个', () => {
  it('主题比一打多：叶子只画十二片，数还是真的（防：小卡和读屏把二十个说成十二个）', () => {
    const [stem] = planOf(testTree({ trunks: [1], topics: [20] }), 'topic', SINCE).stems;
    expect(stem!.leaves).toHaveLength(12);
    expect(stem!.holds).toEqual({ what: 'topic', count: 20 });
  });
  it('没分到下级分支里的主题合成一片「其他」，它不算一个下级分支', () => {
    const tree = testTree({ trunks: [1], topics: [18], twigs: 3 });
    const branch = tree.trunks[0]!.children[0]!;
    const loose = { ...branch, topics: branch.topics + 1, topicList: [branch.children[0]!.topicList![0]!] };
    const [stem] = planOf({ ...tree, trunks: [{ ...tree.trunks[0]!, children: [loose] }] }, 'twig', SINCE).stems;
    expect(stem!.leaves.map((leaf) => leaf.name).at(-1)).toBe('其他');
    expect(stem!.leaves).toHaveLength(4);
    expect(stem!.holds).toEqual({ what: 'twig', count: 3 });
  });
  it('主题太多、后台没逐个给时，照它说的数', () => {
    const [stem] = planOf(testTree({ trunks: [1], topics: [160], unlisted: true }), 'topic', SINCE).stems;
    expect(stem!.leaves).toHaveLength(1);
    expect(stem!.holds).toEqual({ what: 'topic', count: 160 });
  });
  it('窗口窄、一根主干一根茎：数分支；一根茎一个主题：数方面', () => {
    expect(planOf(small, 'branch', SINCE).stems.map((stem) => stem.holds)).toEqual([{ what: 'branch', count: 2 }, { what: 'branch', count: 1 }]);
    expect(planOf(small, 'facet', SINCE).stems.every((stem) => stem.holds.what === 'facet' && stem.holds.count === stem.leaves.length)).toBe(true);
  });
});

describe('最近更新', () => {
  it('最近动过、又有新收藏来的，叶子和最新那几根线是绿的', () => {
    const plan = planOf(small, 'topic', SINCE);
    const newest = small.river.heaps.length - 1;
    for (const leaf of leaves(plan)) {
      expect(leaf.fresh).toBe(leaf.updatedAt >= SINCE);
      for (const line of leaf.lines) if (line.fresh) expect(line.heap).toBe(newest);
      if (!leaf.fresh) expect(leaf.lines.some((line) => line.fresh)).toBe(false);
    }
  });
  it('更新的太多时只亮一部分，全亮就等于没亮', () => {
    const busy = planOf(testTree({ trunks: [8, 8, 8, 8], topics: [6], items: 3, heaps: 1 }), 'topic', '2026-11-01T00:00:00Z');
    expect(busy.capped).toBe(true);
    expect(leaves(busy).filter((leaf) => leaf.fresh)).toHaveLength(19);
  });
});

describe('少见的情形', () => {
  it('一条收藏都不剩的主题还在树上，线从树干起，不从土里起', () => {
    const tree = withFirst({ items: 0, heaps: [], facets: 3 });
    const [first] = leaves(planOf(tree, 'topic', SINCE));
    expect(first!.lines).toEqual([expect.objectContaining({ heap: NO_HEAP, fresh: false })]);
    // 一根茎一个主题时整根茎也只有这一根，在最顶上那片（防：几个方面补出几根来，像收过几条）
    const [stem] = planOf(tree, 'facet', SINCE).stems;
    expect(stem!.leaves.map((leaf) => leaf.lines.map((line) => line.heap))).toEqual([[], [], [NO_HEAP]]);
  });
  it('直接挂在主干上的主题也画得出来', () => {
    const tree = structuredClone(small) as unknown as { trunks: { topicList: unknown[]; topics: number; children: { topicList: unknown[] }[] }[] };
    tree.trunks[1]!.topicList = [{ ...(tree.trunks[0]!.children[0]!.topicList[0] as object), id: 'n9direct' }];
    const plan = planOf(tree as unknown as typeof small, 'topic', SINCE);
    const stem = plan.stems.find((one) => one.leaves.some((leaf) => leaf.key === 'n9direct'))!;
    expect(stem).toMatchObject({ name: '其他', title: '其他', bare: false, target: { kind: 'node', id: small.trunks[1]!.id } });
  });
  it('还没有主题的主干不占地方', () => {
    const bare = { ...small, trunks: [...small.trunks, { ...small.trunks[0]!, id: 'n0空', name: '写作', topics: 0, items: 0, children: [], topicList: [] }] };
    expect(planOf(bare, 'topic', SINCE).stems.some((stem) => stem.trunk === 2)).toBe(false);
  });
});
