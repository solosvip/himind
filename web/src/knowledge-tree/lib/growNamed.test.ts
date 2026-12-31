import { describe, expect, it } from 'vitest';
import type { KnowledgeTree } from '../../bridge';
import type { Squeeze } from './arrange';
import { boxOf, lay, type Grown, type Size } from './grow';
import { growNamed } from './growNamed';
import { spotsFor } from './lit';
import { grainsFor, planOf, type Grain } from './plan';
import { SINCE, testTree, type TreeSpec } from './testTree';
import { roomFor, type Chains } from './titles';

/** 照「一个汉字一个字号宽、字母半个」量：真浏览器里量出来差不多 */
const measure = (text: string, size: number) => [...text].reduce((sum, c) => sum + (c > '\u00ff' ? size : size * 0.55), 0);

const TREES: Record<string, TreeSpec> = {
  三十来个主题: { trunks: [3, 3], topics: [6], heaps: 6 },
  三百个主题: { trunks: [5, 5, 5], topics: [20], twigs: 4, heaps: 8 },
  没有分支: { trunks: [17, 10, 9, 14, 8, 4, 7, 10, 3, 6, 5, 2, 3, 1], direct: true, heaps: 8 },
  一千个主题: { trunks: [6, 6, 6, 7], topics: [40], twigs: 5, items: 3, heaps: 8, grain: 'month', unlisted: true },
};
/** 去掉侧栏、右栏和工具栏，树那一块多大 */
const WINDOWS: Record<string, Size> = { '1440×900': { width: 796, height: 848 }, '1100×700': { width: 456, height: 648 } };

/** 每个主题一串号：它自己、下级分支、分支、主干，和最近更新那一页给的一样 */
const chainsIn = (tree: KnowledgeTree): string[][] =>
  tree.trunks.flatMap((trunk) => [
    ...(trunk.topicList ?? []).map((topic) => [topic.id, trunk.id]),
    ...trunk.children.flatMap((branch) => [
      ...(branch.topicList ?? []).map((topic) => [topic.id, branch.id, trunk.id]),
      ...branch.children.flatMap((twig) => (twig.topicList ?? []).map((topic) => [topic.id, twig.id, branch.id, trunk.id])),
    ]),
  ]);

/** 一屏六回，每回动到散在各处的三个主题 */
function entriesOf(tree: KnowledgeTree): Chains[] {
  const every = chainsIn(tree);
  return Array.from({ length: 6 }, (_, n) => [0, 1, 2].map((k) => every[(n * 7 + k * 11) % every.length]!));
}

interface Span {
  key: string;
  left: number;
  right: number;
  top: number;
  bottom: number;
}
const overlap = (a: Span, b: Span) => a.left < b.right - 0.01 && b.left < a.right - 0.01 && a.top < b.bottom - 0.01 && b.top < a.bottom - 0.01;

/** 写出来的名字压着了谁：别的名字、主干的名字、别的茎上的叶子 */
function crowded(out: Grown): string[] {
  const [half, trunkHalf] = [out.nameSize * 0.56, out.trunkSize * 0.56];
  const names = out.stems.filter((stem) => stem.says).map(({ key, x, says, nameY }): Span => ({
    key, left: x - half, right: x + half, top: nameY - measure(says, out.nameSize), bottom: nameY,
  }));
  const trunks = out.trunkNames.map(({ name, x, top, bottom }): Span => ({ key: name, left: x - trunkHalf, right: x + trunkHalf, top, bottom }));
  const leaves = out.stems.map(({ key, x, y, radius, tall }): Span => ({ key, left: x - radius, right: x + radius, top: y - tall, bottom: y }));
  return names.flatMap((one, i) =>
    [...names.slice(i + 1), ...trunks, ...leaves.filter((leaf) => leaf.key !== one.key)]
      .filter((other) => overlap(one, other))
      .map((other) => `${one.key} 压着 ${other.key}`),
  );
}

/** 叶子从松到紧一步步缩 */
const SQUEEZES: readonly Squeeze[] = [
  {}, { leaf: 0.8 }, { leaf: 0.64 }, { leaf: 0.64, fewTrunks: true }, { leaf: 0.6, lead: 0.8, fewTrunks: true },
];

const CASES = Object.entries(TREES).flatMap(([many, spec]) => Object.entries(WINDOWS).map(([window, size]) => ({ many, window, spec, size })));

describe.each(CASES)('最近更新的树：$many，$window 的窗口', ({ spec, size }) => {
  const tree = testTree(spec);
  const all = entriesOf(testTree({ ...spec, unlisted: false }));
  const [now] = all as [Chains, ...Chains[]];
  const out = growNamed(tree, size, measure, SINCE, { now, all });

  it('先缩没亮的叶子，缩到头还摆不下才换成一根主干一根茎（防：窗口窄一点就只剩几根光杆）', () => {
    const fits = (grain: Grain, squeeze: Squeeze) => {
      const plan = planOf(tree, grain, SINCE);
      return !('needs' in lay(plan, tree, boxOf(size), measure, 0, 0, true, { ...squeeze, names: roomFor(plan, [now], measure) }));
    };
    const fine = grainsFor(tree).filter((grain) => grain !== 'branch');
    const room = fine.some((grain) => fits(grain, {})) || SQUEEZES.some((squeeze) => fits(fine.at(-1)!, squeeze));
    expect(out.plan.grain === 'branch').toBe(!room);
  });

  it('点中的那几处名字都在，谁也不压谁（防：换了画法名字丢了，或者压在别的叶子上）', () => {
    const lit = new Set(spotsFor(out, now).map((spot) => spot.stem));
    expect(lit.size).toBeGreaterThan(0);
    // 主干自己的那一枝亮了几个主题时，写的就是顶上主干的名字
    const crowned = new Set(out.trunkNames.filter((name) => name.lift !== undefined).map((name) => name.trunk));
    expect(new Set(out.stems.filter((stem) => stem.says || (crowned.has(stem.trunk) && lit.has(stem.key))).map((stem) => stem.key))).toEqual(lit);
    expect(crowded(out)).toEqual([]);
  });
});

describe('没有分支的主干，最近更新里怎么写', () => {
  const tree = testTree(TREES.没有分支!);
  const [coffee, bike] = [tree.trunks[0]!, tree.trunks[1]!];
  const latest = [...coffee.topicList!].sort((a, b) => b.updatedAt.localeCompare(a.updatedAt)), first = latest[0]!;
  const one: Chains = [[first.id, coffee.id]], two: Chains = [...one, [latest[1]!.id, coffee.id]];
  const at = (now: Chains) => {
    const out = growNamed(tree, WINDOWS['1440×900']!, measure, SINCE, { now, all: [one, two] });
    const stem = out.stems.find((each) => each.trunk === 0)!;
    return { out, stem, crown: out.trunkNames.find((name) => name.trunk === 0)! };
  };

  it('只亮一个主题：主题的名字挨着叶子，主干的名字站在它上头，两个不碰', () => {
    const { stem, crown } = at(one);
    expect(stem.says).toBe(first.name);
    expect([crown.x, crown.name]).toEqual([stem.x, coffee.name]);
    expect(stem.nameY - measure(first.name, 12.5) - crown.bottom).toBeGreaterThan(4);
  });

  it('亮几个的、没亮的，主干的名字落到叶子上头（防：底下空着一截，名字飘在半空）', () => {
    const { out, stem, crown } = at(two);
    expect([stem.says, crown.bottom]).toEqual(['', stem.nameY]);
    const [other, name] = [out.stems.find((each) => each.trunk === 1)!, out.trunkNames.find((each) => each.trunk === 1)!];
    expect([name.name, name.bottom]).toEqual([bike.name, other.nameY]);
  });

  it('换着点时别的都不动，只有名字上下让', () => {
    const spots = (out: Grown) => [out.stems.map(({ key, x, y, nameY }) => [key, x, y, nameY]), out.trunkNames.map(({ trunk, x }) => [trunk, x])];
    expect(spots(at(two).out)).toEqual(spots(at(one).out));
  });
});

describe('最近更新换着点', () => {
  it('六回的名字都留得下时，树一动不动（防：点一下整棵树跳一下）', () => {
    const tree = testTree(TREES.三十来个主题!);
    const all = entriesOf(tree);
    const [first, ...rest] = all.map((now) => {
      const { plan, stems, trunkNames } = growNamed(tree, WINDOWS['1440×900']!, measure, SINCE, { now, all });
      return { grain: plan.grain, stems: stems.map(({ key, x, y, nameY, radius }) => [key, x, y, nameY, radius]), trunkNames };
    });
    for (const one of rest) expect(one).toEqual(first);
  });
});
