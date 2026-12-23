// 假外框的知识库树：照后台回的样子编一棵够大的树（四个主干、几十个主题），题目全是编的日常小事。
import { KNOWLEDGE_BRANCH_PATH, KNOWLEDGE_TREE_PATH } from '../knowledge/api';

/** 一处底下：再分几处，或直接是一串主题 */
type Below = { [name: string]: Below | string };

const SHAPE: Below = {
  咖啡: {
    冲煮: {
      手冲: '手冲发酸怎么调 水温该用几度 闷蒸要不要做 粉水比从几开始 注水分几段',
      意式: '浓缩流得太快 奶泡打不细 压粉用多大力',
      冷萃: '冷萃泡多久 冷萃用多粗的粉',
    },
    豆子: '烘得深浅差在哪 开封以后怎么存 养豆要几天 风味怎么记下来',
    器具: '手磨和电磨怎么选 手冲壶要不要控温 滤纸有没有味道 电子秤值不值得买',
  },
  阳台种花: {
    浇水: '叶子发黄先看什么 盆土多干再浇 出门一周怎么办 自来水要不要晒',
    光照: '朝北阳台能种什么 夏天要不要遮阴 补光灯开多久',
    土和肥: '旧土能不能再用 缓释肥放多少 薄肥到底多薄 什么时候换盆',
    病虫: '蚜虫怎么弄掉 小黑飞从哪来 白粉病要不要剪叶',
    品种: { 月季: '花谢了剪到哪 叶子长黑斑', 多肉: '徒长了还能救吗 冬天断水多久' },
  },
  骑车: {
    保养: '链条多久上一次油 刹车皮磨到哪要换 胎压打多少 变速跳挡怎么调',
    装备: '头盔几年一换 尾灯白天要不要开 手套选长指还是半指',
    路上: '长距离怎么补水 爬坡用什么齿比 膝盖外侧疼 坐垫高度怎么定',
  },
  做饭: {
    灶上: '米饭夹生怎么补救 青菜一炒就出水 煎鱼怎样不破皮 糖色炒到什么时候',
    备料: '肉要不要腌过夜 姜蒜什么时候下 干货泡发要多久',
    保存: '剩菜能放几天 冻肉怎么解冻 香料怎么存',
  },
};

/** 存下的时间分成几组：八个星期 */
const WEEKS = ['11-02', '11-09', '11-16', '11-23', '11-30', '12-07', '12-14', '12-21'].map((day) => `2026-${day}`);

const DAY = 86400000;
const NOW = Date.parse('2026-12-23T09:00:00Z');

function fakeTree() {
  let made = 0;
  let step = 0;
  /** 每回要一个，顺序固定，每次开都一样 */
  const roll = (below: number) => (step = (step * 137 + 71) % 1009) % below;
  const id = () => `n${String(++made).padStart(10, '0')}`;
  const heaped = WEEKS.map(() => ({ items: 0, loose: 0 }));

  const topic = (name: string) => {
    const items = 1 + roll(roll(5) === 0 ? 12 : 5);
    const newest = roll(8) === 0 ? 7 : roll(WEEKS.length);
    const heaps = new Map<number, number>();
    for (let i = 0; i < items; i++) {
      const heap = Math.max(0, newest - roll(3));
      heaps.set(heap, (heaps.get(heap) ?? 0) + 1);
      heaped[heap]!.items++;
    }
    const at = Math.min(NOW - roll(20) * 3600000, Date.parse(`${WEEKS[newest]}T08:00:00Z`) + roll(3) * DAY);
    return {
      id: id(), name, items, facets: 1 + roll(3), written: roll(4) !== 0, updated_at: new Date(at).toISOString(),
      heaps: [...heaps].sort((a, b) => a[0] - b[0]),
    };
  };

  const place = (name: string, below: Below | string, depth: number): Record<string, unknown> & { topics: number; items: number; updated_at: string } => {
    const self = { id: id(), kind: ['trunk', 'branch', 'twig'][depth]!, name };
    const list = typeof below === 'string' ? below.split(' ').map(topic) : [];
    const children = typeof below === 'string' ? [] : Object.entries(below).map(([child, under]) => place(child, under, depth + 1));
    const parts = [...list.map((one) => ({ topics: 1, items: one.items, updated_at: one.updated_at })), ...children];
    return {
      ...self,
      topics: parts.reduce((sum, one) => sum + one.topics, 0),
      items: parts.reduce((sum, one) => sum + one.items, 0),
      updated_at: parts.map((one) => one.updated_at).sort().at(-1)!,
      children,
      list,
    };
  };

  const trunks = Object.entries(SHAPE).map(([name, below]) => place(name, below, 0));
  const flat: ReturnType<typeof topic>[] = [];
  const walk = (node: Record<string, unknown>) => {
    flat.push(...(node.list as ReturnType<typeof topic>[]));
    (node.children as Record<string, unknown>[]).forEach(walk);
  };
  trunks.forEach(walk);
  heaped[WEEKS.length - 1]!.loose = 4;
  heaped[WEEKS.length - 1]!.items += 4;
  const items = heaped.reduce((sum, one) => sum + one.items, 0);
  return {
    totals: { items, entries: items * 2, topics: flat.length, written: flat.filter((one) => one.written).length },
    waiting: 3,
    recent: [...flat]
      .sort((a, b) => b.updated_at.localeCompare(a.updated_at))
      .slice(0, 4)
      .map(({ id, name, items, written, updated_at }) => ({ id, name, items, written, updated_at })),
    trunks,
    river: { grain: 'week', heaps: WEEKS.map((start, i) => ({ start, ...heaped[i]! })), flows: [] },
  };
}

type Place = ReturnType<typeof fakeTree>['trunks'][number];
type Held = { id: string; name: string; items: number; written: boolean; updated_at: string; facets: number };

const FACETS = ['先看什么', '怎么做', '多久一次', '常见的错', '换个办法'];

/** 主题列表里的一行：几个方面、各种标记几句，照它的号编，每回一样 */
function row(topic: Held, at: number) {
  const seed = Number(topic.id.slice(1));
  return {
    id: topic.id, name: topic.name, items: topic.items, written: topic.written, starred: seed % 7 === 0, updated_at: topic.updated_at,
    ...(topic.written ? { line: `${topic.name}：先试最省事的那一样，不行再换下一样，记下哪回管用。` } : {}),
    marks: { confirmed: topic.written ? 1 + (seed % 4) : 0, single: seed % 3, disputed: 0, wrong: at % 5 === 2 ? 1 : 0, opinion: 0 },
    facets: FACETS.slice(seed % 3, (seed % 3) + topic.facets).map((name) => ({ name, updated_at: topic.updated_at })),
  };
}

/** 一处和它上面几层 */
function find(places: readonly Place[], id: string, above: Place[] = []): { place: Place; path: Place[] } | null {
  for (const place of places) {
    if (place.id === id) return { place, path: above };
    const below = find(place.children as Place[], id, [...above, place]);
    if (below) return below;
  }
  return null;
}

const under = (place: Place): Held[] => [...(place.list as Held[]), ...(place.children as Place[]).flatMap(under)];

function fakeBranch(id: string, rows: number) {
  const found = find(fakeTree().trunks as Place[], id);
  if (!found) return null;
  const { place, path } = found;
  const node = ({ id, kind, name, topics, items, updated_at }: Place) => ({ id, kind, name, topics, items, updated_at });
  const group = (from: Place, topics: Held[]) => ({ node: node(from), topics: topics.length, rows: topics.slice(0, rows).map(row) });
  const own = place.list as Held[];
  return {
    node: node(place),
    path: path.map(({ id, name }) => ({ id, name })),
    groups: [...(own.length ? [group(place, own)] : []), ...(place.children as Place[]).map((child) => group(child, under(child)))],
  };
}

/** 不是知识库的路回 null */
export function answerKnowledge(method: string, path: string, query = new URLSearchParams()): { status: number; body: unknown } | null {
  if (method !== 'GET') return null;
  if (path === KNOWLEDGE_TREE_PATH) return { status: 200, body: fakeTree() };
  if (path !== KNOWLEDGE_BRANCH_PATH) return null;
  const page = fakeBranch(query.get('id') ?? '', Number(query.get('rows') ?? 6));
  return page ? { status: 200, body: page } : { status: 404, body: { error: '这一处已经不在树上了' } };
}
