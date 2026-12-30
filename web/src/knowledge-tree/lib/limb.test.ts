import { describe, expect, it } from 'vitest';
import type { KnowledgeBranch, KnowledgeNode, TopicRow } from '../../bridge';
import { pointOn, POINTS } from '../../strands';
import { layLimb } from './limb';
import { SINCE } from './testTree';

/** 照「一个汉字一个字号宽、字母半个」量 */
const measure = (text: string, size: number) => [...text].reduce((sum, c) => sum + (c > '\u00ff' ? size : size * 0.55), 0);

const DESK = { width: 1100, height: 760 };

const node = (id: string): KnowledgeNode =>
  ({ id, kind: 'branch', name: `第 ${id} 处`, path: [], items: 0, topics: 0, updatedAt: SINCE }) as unknown as KnowledgeNode;

const row = (id: string, day: number, items = 4): TopicRow => ({
  id,
  name: `编的主题 ${id}`,
  line: null,
  below: [],
  items,
  written: true,
  starred: false,
  doubts: 0,
  marks: { confirmed: 1, single: 0, disputed: 0, wrong: 0 } as TopicRow['marks'],
  facets: [{ name: '做法', updatedAt: `2026-12-${String(day).padStart(2, '0')}T00:00:00Z` }],
  updatedAt: `2026-12-${String(day).padStart(2, '0')}T00:00:00Z`,
});

/** 一页：own 是直接挂着的主题几个，其余每个数是一个下一层、里面几个主题 */
function page(own: number, below: number[], items = 4): KnowledgeBranch {
  const group = (id: string, count: number) => ({
    node: node(id),
    topics: count,
    // 和后台一样：最近更新的在前
    rows: Array.from({ length: count }, (_, i) => row(`${id}-${i}`, (i % 27) + 1, items)).reverse(),
  });
  return {
    node: node('here'),
    path: [],
    groups: [...(own ? [group('here', own)] : []), ...below.map((count, i) => group(`g${i}`, count))],
  };
}

const lay = (input: KnowledgeBranch, box = DESK) => layLimb(input, box, measure, SINCE);

describe('一层那一页', () => {
  it('下面分着组时，一组不到六个全列，多了列最近更新的四个和一行「还有 N 个」（防：一层下面东西多时一页拉不到头）', () => {
    const out = lay(page(0, [5, 9]));
    expect(out.rows.filter((one) => !one.more)).toHaveLength(9);
    expect(out.rows.filter((one) => one.more).map((one) => one.more!.count)).toEqual([5]);
    const listed = out.rows.filter((one) => one.topic?.id.startsWith('g1-')).map((one) => one.topic!.id);
    expect(listed).toEqual(['g1-8', 'g1-7', 'g1-6', 'g1-5']);
  });

  it('直接挂着的主题全列，不收起（防：最里面那一层看不全）', () => {
    const out = lay(page(40, []));
    expect(out.rows).toHaveLength(40);
    expect(out.rows.every((one) => !one.more)).toBe(true);
    expect(out.height).toBeGreaterThan(DESK.height);
  });

  it('行和行不叠、从上到下排，叶子在字的左边（防：名字压着叶子）', () => {
    for (const box of [DESK, { width: 1440, height: 900 }, { width: 520, height: 400 }]) {
      const out = lay(page(3, [4, 7, 2]), box);
      const ys = out.rows.map((one) => one.y);
      ys.slice(1).forEach((y, i) => expect(y - ys[i]!, `${box.width}`).toBeGreaterThanOrEqual(50));
      for (const one of out.rows) for (const leaf of one.leaves) expect(leaf.x + leaf.radius).toBeLessThanOrEqual(out.textLeft);
      // 字那一边至少留得下十来个字
      expect(box.width - out.textLeft, `${box.width}`).toBeGreaterThanOrEqual(200);
    }
  });

  it('收藏很多时一根线代表几条，线不超过上限（防：几千条时页面画不动）', () => {
    const out = lay(page(120, [], 60));
    expect(out.per).toBeGreaterThan(1);
    expect(out.strands.length).toBeLessThanOrEqual(640);
  });

  it('组名坐在自己那股线的上面，没有分出组的不写组名（防：线从字上穿过去）', () => {
    const out = lay(page(2, [3, 8]));
    expect(out.names.map((one) => one.node.id)).toEqual(['g0', 'g1']);
    // 键盘和读屏照它排先后：组名记着自己那一组的头一行
    expect(out.names.map((one) => one.first)).toEqual(['g0-2', 'g1-7']);
    for (const name of out.names) {
      // 字占的那一块：左边让出 8 的内边距，从落脚处往上 8 到 32
      const from = name.left + 8, to = from + measure(name.node.name, 18), top = name.y - 32, bottom = name.y - 8;
      expect(top).toBeGreaterThan(0);
      for (const strand of out.strands) {
        for (let i = 0; i < POINTS - 1; i++) {
          for (let q = 0; q < 16; q++) {
            const [x, y] = pointOn(strand.path, i, q / 16);
            if (x > from && x < to) expect(y > bottom || y < top, `${name.node.id} ${strand.key}`).toBe(true);
          }
        }
      }
    }
  });

  it('组名、后面那个数都不碰自己那几行的叶子（防：窄窗口里数字压在叶子上）', () => {
    for (const width of [464, 504, 700, 1100, 1440]) {
      for (const name of ['冲煮', '名字很长的一处写了十几个字']) {
        const one = page(0, [8, 3]);
        const groups = one.groups.map((group) => ({ ...group, node: { ...group.node, name, topics: group.topics } }));
        const out = lay({ ...one, groups }, { width, height: 900 });
        for (const { left, y, count } of out.names) {
          const to = left + 8 + measure(name, 18) + (count > 5 ? 8 + measure(String(count), 12) : 0);
          for (const { x, y: at, radius } of out.rows.flatMap((row) => row.leaves)) {
            // 字坐在落脚处往上 8；叶子从叶柄往上长一个半径多一点
            const touching = x - radius < to && at - radius * 1.08 < y - 8 && at > y - 32;
            expect(touching, `${width} ${name}`).toBe(false);
          }
        }
      }
    }
  });

  it('窄窗口里字紧跟着这一页最长的那一排叶子，一片的省下的地方给名字；宽窗口每一页都从同一条竖线起（防：两边空着，名字却截成「…」）', () => {
    const gap = (facets: number, width: number) => {
      const one = page(4, []), group = one.groups[0]!;
      const rows = group.rows.map((topic) => ({ ...topic, facets: Array.from({ length: facets }, () => topic.facets[0]!) }));
      const out = lay({ ...one, groups: [{ ...group, rows }] }, { width, height: 760 });
      return out.textLeft - Math.max(...out.rows.flatMap((row) => row.leaves.map((leaf) => leaf.x + leaf.radius)));
    };
    for (const width of [464, 504, 760]) for (const facets of [1, 3]) expect(gap(facets, width), `${width} ${facets}`).toBeCloseTo(28, 0);
    expect(gap(7, 464)).toBeGreaterThan(0);
    expect(gap(1, 1100)).toBeGreaterThan(100);
  });

  it('左边竖写的名字那一竖条里没有线（防：线从名字上穿过去，读不清）', () => {
    for (const [box, clear] of [[{ width: 1440, height: 900 }, 100], [{ width: 820, height: 700 }, 100], [{ width: 520, height: 400 }, 48]] as const) {
      const out = lay(page(40, [], 30), box);
      for (const strand of out.strands) {
        for (let i = 0; i < strand.path.length; i += 2) {
          // 名字停在每一屏的上半截；页面最底下那一屏，线束往左下角斜出去
          if (strand.path[i + 1]! < out.height - box.height * 0.6) expect(strand.path[i], `${box.width}`).toBeGreaterThanOrEqual(clear - 8);
        }
      }
    }
  });

  it('题目、一句话、下面几页的小名字都有的那一行高一截；没有一句话的不用；窄窗口只留题目，也不用（防：小名字压着下一行；行距忽大忽小）', () => {
    const under = page(3, []), below = [{ id: 'b', name: '归在下面的', short: null }];
    const rows = under.groups[0]!.rows.map((one, i) => ({ ...one, line: i ? '一句话' : null, below: i < 2 ? below : [] }));
    const nested: KnowledgeBranch = { ...under, groups: [{ ...under.groups[0]!, rows }] };
    const steps = (box: { width: number; height: number }) => {
      const ys = lay(nested, box).rows.map((one) => Math.round(one.y));
      return ys.slice(1).map((y, i) => y - ys[i]!);
    };
    expect(steps(DESK)).toEqual([86, 86]);
    expect(new Set(steps({ width: 700, height: 760 })).size).toBe(1);
  });

  it('窄窗口里题目一行放不下的那一行高出一行字，放得下的、宽窗口都不变（防：题目截成「…」；折成两行压着下一行）', () => {
    const one = page(3, []), group = one.groups[0]!;
    const rows = group.rows.map((topic, i) => ({ ...topic, name: i === 1 ? '编出来的一个很长的题目怎么办' : '短题目' }));
    const steps = (width: number) => {
      const ys = lay({ ...one, groups: [{ ...group, rows }] }, { width, height: 760 }).rows.map((row) => row.y);
      return ys.slice(1).map((y, i) => y - ys[i]!);
    };
    // 行高算在各行中间：高出来的 27 上下各分一半
    expect(steps(464).map((step) => step.toFixed(1))).toEqual(['89.5', '89.5']);
    expect(steps(1100).map((step) => step.toFixed(1))).toEqual(['76.0', '76.0']);
  });

  it('列出来的下面还归着几个时，「还有 N 个」那一股不把它们的收藏全算上（防：两个主题的那一股比四个的还粗）', () => {
    const full = page(0, [6]), group = full.groups[0]!;
    const rows = group.rows.map((one) => ({ ...one, below: ['一', '二'].map((name) => ({ id: `${one.id}${name}`, name, short: null })) }));
    // 六个各四条，归在头四个下面的八个各四条
    const out = lay({ ...full, groups: [{ ...group, node: { ...group.node, items: 56 }, rows }] });
    const more = out.rows.find((one) => one.more)!;
    expect(out.strands.filter((one) => one.key.startsWith(`${more.key}|`))).toHaveLength(8);
  });

  it('排两回一样（防：每次打开线都换样子）', () => {
    const a = lay(page(3, [6])), b = lay(page(3, [6]));
    expect(a.strands.map((one) => [...one.path])).toEqual(b.strands.map((one) => [...one.path]));
  });
});
