// 往右站时左边早就碰不着的扔掉不比（standing.ts）：快是快了，树上每根茎站的地方要和跟全部比的老算法一模一样。
import { afterEach, describe, expect, it, vi } from 'vitest';
import type { KnowledgeTree } from '../../bridge';
import { growTree, type Grown, type Size } from './grow';
import { growNamed } from './growNamed';
import type { Standing, Taken } from './standing';
import { SINCE, testTree, type TreeSpec } from './testTree';

const how = vi.hoisted(() => ({ everyone: false }));

vi.mock('./standing', async (original) => {
  const { standing } = await original<typeof import('./standing')>();
  /** 老算法：跟已经站好的每一样都比一遍 */
  const everyone = (gap: number): Standing => {
    const taken: Taken[] = [];
    return {
      take: (one) => void taken.push(one),
      clear(from, parts) {
        let at = from;
        for (const [half, top, bottom] of parts) {
          for (const one of taken) if (one.top < bottom && one.bottom > top) at = Math.max(at, one.right + half + one.loose * gap);
        }
        return at;
      },
    };
  };
  return { standing: (gap: number, widest: number) => (how.everyone ? everyone(gap) : standing(gap, widest)) };
});

afterEach(() => {
  how.everyone = false;
});

/** 照「一个汉字一个字号宽、字母半个」量：真浏览器里量出来差不多 */
const measure = (text: string, size: number) => [...text].reduce((sum, c) => sum + (c > '\u00ff' ? size : size * 0.55), 0);

const TREES: Record<string, TreeSpec> = {
  一个主题: { trunks: [1], topics: [1], heaps: 2 },
  十来个主题: { trunks: [2, 1, 3], topics: [2, 1, 3], heaps: 4 },
  八十个主题: { trunks: [5, 3, 6], topics: [6, 4, 8], heaps: 6, seed: 11 },
  六百个主题: { trunks: [8, 5, 9, 10], topics: [20, 14], twigs: 5, heaps: 8, seed: 23 },
  三千个主题: { trunks: [12, 12, 12, 12, 12, 12], topics: [42], twigs: 6, items: 3, heaps: 10, grain: 'month', unlisted: true },
};
const WINDOWS: Record<string, Size> = { 大窗口: { width: 1920, height: 1080 }, 平常的窗口: { width: 1200, height: 848 }, 窄窗口: { width: 520, height: 400 } };
const CASES = Object.entries(TREES).flatMap(([many, spec]) => Object.entries(WINDOWS).map(([window, size]) => ({ many, window, spec, size })));

/** 茎、主干的名字各站在哪 */
const places = ({ width, stems, trunkNames }: Grown) => ({ width, trunkNames, stems: stems.map(({ key, x, y, nameY }) => ({ key, x, y, nameY })) });

/** 同一棵树两种算法各排一回 */
function both(grow: () => Grown) {
  const [quick, slow] = [false, true].map((everyone) => {
    how.everyone = everyone;
    return places(grow());
  });
  return { quick, slow };
}

describe.each(CASES)('$many，$window', ({ spec, size }) => {
  const tree: KnowledgeTree = testTree(spec);

  it('整棵树：每根茎、每个主干名字和跟全部比的一样（防：省时间省错了，名字压到一起）', () => {
    const { quick, slow } = both(() => growTree(tree, size, measure, SINCE));
    expect(quick!.stems.length).toBeGreaterThan(0);
    expect(quick).toEqual(slow);
  });

  it('最近更新只写亮着的几个名字、别的叶子缩小：也一样', () => {
    const [first, ...rest] = tree.trunks.flatMap((trunk) => trunk.children.map((branch) => [branch.id, trunk.id]));
    const { quick, slow } = both(() => growNamed(tree, size, measure, SINCE, { now: [first!], all: [[first!], rest.slice(0, 4)] }));
    expect(quick).toEqual(slow);
  });
});
