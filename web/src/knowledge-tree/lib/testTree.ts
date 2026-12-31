// 检查用的假树：照「几根主干、每根几个分支、每个分支几个主题」编一棵，名字和数都是编的，每次编出来一样。
import type { KnowledgeTree, TreeNode, TreeTopic } from '../../bridge';
import { seeded } from './seeded';

export interface TreeSpec {
  /** 每根主干有几个分支；direct 的没有分支，写的是直接挂着几个主题 */
  trunks: readonly number[];
  direct?: boolean;
  /** 每个分支几个主题（从这几个数里轮着取） */
  topics?: readonly number[];
  /** 每个分支再分几个下级分支（0 是不分） */
  twigs?: number;
  /** 每个主题最多几条收藏 */
  items?: number;
  /** 土里几组点 */
  heaps?: number;
  grain?: KnowledgeTree['river']['grain'];
  /** 不逐个给主题（主题太多时后台就这样） */
  unlisted?: boolean;
  seed?: number;
}

export const TODAY = '2026-12-23T04:00:00Z';
/** 从这时候起算最近更新 */
export const SINCE = '2026-12-20T16:00:00Z';

const TRUNKS = ['咖啡', '骑行与保养', '种菜', 'Photography', '木工', '看展', '露营', '学琴', '养猫', '烘焙'];
const BRANCHES = ['冲煮', '器具', '豆子', '水温与时间', 'Latte Art', '保养', '路线', '入门', '常见问题', '省钱的办法', '翻车现场', '一周计划'];
const TOPICS = ['手冲发酸怎么调', '水温多少合适', '闷蒸要不要做', '磨豆机要不要买贵的', '链条多久上一次油', '阳台能不能种番茄', '光圈怎么选', '新手先学哪一样'];

const day = (back: number) => new Date(Date.parse(TODAY) - back * 86400000).toISOString().replace(/\.\d+Z$/, 'Z');

export function testTree({
  trunks, direct = false, topics = [1], twigs = 0, items = 6, heaps = 6, grain = 'week', unlisted = false, seed = 7,
}: TreeSpec): KnowledgeTree {
  const random = seeded(seed);
  const upTo = (most: number) => 1 + Math.floor(random() * most);
  let made = 0;
  const flows = new Map<string, Map<number, number>>();
  const newest = new Map<number, number>();

  const topic = (): TreeTopic => {
    const id = `n9${String(++made).padStart(6, '0')}`;
    const share = new Map<number, number>();
    for (let i = upTo(items); i > 0; i--) {
      const heap = Math.floor(random() * heaps);
      share.set(heap, (share.get(heap) ?? 0) + 1);
    }
    const own = [...share].sort((a, b) => a[0] - b[0]);
    const last = own.at(-1)![0];
    for (const [heap, many] of own) newest.set(heap, (newest.get(heap) ?? 0) + many);
    const updatedAt = day(last === heaps - 1 ? random() * 6 : (heaps - last) * 7);
    const from = own.reduce((sum, [, many]) => sum + many, 0);
    return { id, name: TOPICS[made % TOPICS.length]!, items: from, facets: upTo(5), written: random() < 0.6, updatedAt, heaps: own };
  };
  const node = (id: string, kind: TreeNode['kind'], name: string, below: TreeNode[], own: TreeTopic[]): TreeNode => {
    const all = [...own, ...below.flatMap(function deep(one): TreeTopic[] {
      return [...(one.topicList ?? []), ...one.children.flatMap(deep)];
    })];
    const updatedAt = all.map((one) => one.updatedAt).sort().at(-1) ?? null;
    const from = all.reduce((sum, one) => sum + one.items, 0);
    return { id, kind, name, takes: null, excludes: null, topics: all.length, items: from, updatedAt, children: below, topicList: own };
  };

  const flowsInto = (id: string, own: readonly TreeTopic[]) => {
    const flow = new Map<number, number>();
    for (const one of own) for (const [heap, many] of one.heaps) flow.set(heap, (flow.get(heap) ?? 0) + many);
    flows.set(id, flow);
  };

  let turn = 0;
  const grown = trunks.map((branches, t) => {
    const name = TRUNKS[t % TRUNKS.length]!;
    if (direct) {
      const own = Array.from({ length: branches }, topic);
      flowsInto(`n0${t}`, own);
      return node(`n0${t}`, 'trunk', name, [], own);
    }
    const children = Array.from({ length: branches }, (_, b) => {
      const id = `n1${t}${String(b).padStart(3, '0')}`;
      const own = Array.from({ length: topics[turn++ % topics.length]! }, topic);
      const below = twigs
        ? Array.from({ length: twigs }, (_x, s) => {
            const mine = own.filter((_one, i) => i % twigs === s);
            return node(`${id}${s}`, 'twig', BRANCHES[(s * 5 + 3) % BRANCHES.length]!, [], mine);
          })
        : [];
      flowsInto(id, own);
      return node(id, 'branch', BRANCHES[(t * 3 + b) % BRANCHES.length]!, below, twigs ? [] : own);
    });
    return node(`n0${t}`, 'trunk', name, children, []);
  });
  const bare = (one: TreeNode): TreeNode => ({ ...one, topicList: null, children: one.children.map(bare) });
  const total = grown.reduce((sum, one) => sum + one.topics, 0);
  return {
    totals: { items: grown.reduce((sum, one) => sum + one.items, 0), entries: total * 2, topics: total, written: Math.floor(total / 2), recent: 3 },
    waiting: 3,
    recent: [],
    trunks: unlisted ? grown.map(bare) : grown,
    river: {
      grain,
      heaps: Array.from({ length: heaps }, (_, i) => {
        const start = day((heaps - 1 - i) * 7 + 2).slice(0, 10);
        return { start, items: (newest.get(i) ?? 0) + (i % 3), loose: i % 3 };
      }),
      flows: [...flows].flatMap(([id, flow]) => [...flow].map(([heap, many]) => ({ node: id, heap, items: many }))),
    },
  };
}
