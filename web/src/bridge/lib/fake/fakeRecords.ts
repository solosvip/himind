// 假外框的待归类和最近更新：放一项、不归类、新增主干、撤回，都记着，两页照记下的回。字全是编的日常小事。
// 页面地址写 ?kbwaiting=0 看待归类空着的样子，?kbrecent=0 看还没有更新的样子，?kbrecent=500 看很长的一列；
// ?kbloose=1 时待归类里还有没上树的几页（fakeLoose.ts）；?kbstudy=1 时最上面两回是 himind 自己读收藏写的：一回写了三页，一回来自拖进来的文件、写的那一页还没上树。
import type { WireItem } from '../protocol';
import { KNOWLEDGE_CHANGE_PATH, KNOWLEDGE_RECENT_PATH, KNOWLEDGE_WAITING_PATH } from '../knowledge/api';
import { topicNamed } from './fakeKnowledgeNames';
import { lookEntry } from './fakeLibrary';
import { changeLoose, looseNow, type Loose } from './fakeLoose';

const NOW = Date.parse('2026-12-23T09:00:00Z');
const ago = (hours: number) => new Date(NOW - hours * 3_600_000).toISOString().replace('.000', '');
const asked = (name: string) => new URLSearchParams(globalThis.location?.search ?? '').get(name);

/** 第 n 条收藏：假外框里有的就指向它（点得开） */
function source(n: number, title: string, author: string, items: readonly WireItem[]) {
  const held = items.length ? items[n % items.length]! : null;
  const platform = held?.source ?? ['x', 'wechat', 'xiaohongshu', 'youtube', 'reddit'][n % 5]!;
  return {
    key: `${platform}/waiting-${n}`,
    ...(held ? { id: held.id } : {}),
    source: platform,
    source_id: `waiting-${n}`,
    author,
    title,
    saved_at: ago(30 + n * 19),
    url: held?.url ?? 'https://example.com/sample',
    state: 'here',
  };
}

interface Told {
  id: string;
  name: string;
  why: string;
  trunk?: string;
  near: { id: string; name: string; path: string[]; kind: string }[];
  /** 哪几条收藏，每条一句说法 */
  from: { n: number; title: string; author: string; claim: string }[];
}

const nearby = (name: string, ...path: string[]) => ({ ...topicNamed(name), path, kind: 'topic' });

const CELLS: Told[] = [
  {
    id: 'w0000000011', name: '手冲时水流该快还是慢', why: '三条都在讲水流，现有主题里没有合适的',
    near: [nearby('手冲发酸怎么调', '咖啡', '冲煮', '手冲')],
    from: [
      { n: 1, title: '细水慢冲，甜味出得多', author: '一间小咖啡', claim: '水流细一点，甜味出得更多' },
      { n: 2, title: '我试了三种注水法', author: '冲煮笔记', claim: '一次倒满和分三次，苦味差得很明显' },
      { n: 3, title: '手冲壶的嘴有讲究', author: '周末烘豆', claim: '细嘴壶更容易稳住水流' },
    ],
  },
  {
    id: 'w0000000012', name: '咖啡渣能不能当花肥', why: '一半讲咖啡，一半讲种菜，两边都沾一点',
    // 还没有像的主题，只说大概在哪一带
    near: [{ ...nearby('浇水', '阳台种花'), kind: 'branch' }],
    from: [
      { n: 4, title: '朝北阳台种了一年', author: '三楼阳台', claim: '咖啡渣晒干了混进土里，薄荷长得快' },
      { n: 5, title: '湿渣直接铺盆里的下场', author: '豆子记录员', claim: '湿的咖啡渣直接铺在土面上，几天就长毛' },
    ],
  },
  {
    id: 'w0000000013', name: '教程的开头怎么写', why: '一句话撑不起一页；再来一条讲开头的就能新建', trunk: 'w0000000002', near: [],
    from: [{ n: 6, title: '一张表看懂手冲', author: '每日一杯', claim: '教程一开头就给结论，急着用的人看一行就够' }],
  },
];

const TRUNK = {
  id: 'w0000000002', name: '写作', takes: '怎么写、怎么讲清楚一件事', excludes: '发到哪、怎么涨粉',
  why: '讲的是怎么写一篇教程，现有主干里没有收它的地方', added_at: ago(50),
};

type Place = { id: string; name: string; path: string[]; kind: string };

interface Row {
  id: string;
  at: string;
  by: 'ai' | 'user';
  item?: ReturnType<typeof source>;
  entry?: { id: string; title: string };
  can_undo: boolean;
  undone_at?: string;
  did: { what: string; topic: Place; text: string }[];
}

const TOPICS = [
  nearby('手冲发酸怎么调', '咖啡', '冲煮', '手冲'),
  nearby('多久浇一次水', '阳台种花', '浇水'),
  nearby('水温多少合适', '咖啡', '冲煮', '手冲'),
];
/** 这三个主题各从哪几个条目来：知识点里第几条 */
const FROM = [[1, 8, 21], [4, 2, 7], [3, 13, 18]];
const WORDS = ['补充「水温」', '新增一条来源', '新建主题', '出现不同说法', '更正了一句'];
/** 一条收藏给同一个主题补了好几处的那一回（每六回有一回） */
const SEVERAL = ['补充「水温」', '补充「磨豆」', '「水温低于 88 度，酸味会盖过甜味」新增一条补充'];

/** 第 i 回做了什么：我改了名字，给一个主题补好几处，给几个主题各做一件 */
function didIn(i: number, mine: boolean): Row['did'] {
  const at = (n: number) => TOPICS[(i + n) % TOPICS.length]!;
  if (mine) return [{ what: 'rename', topic: at(0), text: `改名为「${at(0).name}」` }];
  if (i % 6 === 5) return SEVERAL.map((text) => ({ what: 'add', topic: TOPICS[0]!, text }));
  return Array.from({ length: 1 + (i % 3) }, (_, n) => {
    const text = WORDS[(i + n) % WORDS.length]!;
    return { what: text === '新建主题' ? 'new_topic' : 'add', topic: at(n), text };
  });
}

function history(items: readonly WireItem[], count: number): Row[] {
  return Array.from({ length: count }, (_, i): Row => {
    const mine = i % 7 === 3;
    const entry = lookEntry(FROM[i % FROM.length]![Math.floor(i / FROM.length) % 3]!);
    return {
      id: `r${String(count - i).padStart(10, '0')}`,
      at: ago(2 + i * 21),
      by: mine ? 'user' : 'ai',
      ...(mine ? {} : {
        item: source(i + 10, entry.title, ['一间小咖啡', '三楼阳台', '冲煮笔记'][i % 3]!, items),
        entry,
      }),
      can_undo: true,
      did: didIn(i, mine),
    };
  });
}

/** himind 自己读一条收藏写的两回：没经过条目，归进哪几页都记在这一回里 */
function studied(items: readonly WireItem[]): Row[] {
  const [sour, water, heat] = TOPICS as [Place, Place, Place];
  const file = { key: 'file/notes', source: 'file', source_id: 'notes', author: '', title: '搬家清单', saved_at: ago(1), url: 'himind-local:notes', state: 'here' };
  const row = (id: string, item: Row['item'], did: Row['did']): Row => ({ id, at: ago(1), by: 'ai', item: item!, can_undo: true, did });
  return [
    row('r8000000002', source(3, '我这一年冲咖啡的笔记', '周末烘豆', items), [
      { what: 'add', topic: sour, text: '改了「水温」：94 度才不酸' },
      { what: 'add', topic: heat, text: '新增 2 句' },
      { what: 'add', topic: water, text: '「两天浇一次」又有一处这么说' },
    ]),
    row('r8000000001', file, [{ what: 'new_topic', topic: { id: 'n0000000990', name: '搬家', path: [], kind: 'topic' }, text: '新建这一页，2 句' }]),
  ];
}

interface Change {
  op?: string;
  kind?: string;
  id?: string;
  ids?: string[];
  to?: string;
  name?: string;
  turn?: string;
}

export function fakeRecords() {
  let cells = asked('kbwaiting') === '0' ? [] : [...CELLS];
  let trunk = asked('kbwaiting') === '0' ? null : TRUNK;
  let loose = looseNow();
  let rows: Row[] | null = null;
  let made = 0;
  /** 新建出来的主题、主干：一个一个号 */
  const fresh = (name: string, ...path: string[]) => ({ id: `n${String(901 + made).padStart(10, '0')}`, name, path, kind: 'topic' });
  /** 这一回之前是什么样，撤回时换回去 */
  const before = new Map<string, { cells: Told[]; trunk: typeof trunk; loose: Loose }>();
  const all = (items: readonly WireItem[]) =>
    (rows ??= [...(asked('kbstudy') ? studied(items) : []), ...history(items, Number(asked('kbrecent') ?? 9))]);

  const sentence = (cell: Told, one: Told['from'][number]) => ({
    id: `c${String(one.n).padStart(10, '0')}`, text: one.claim, kind: '做法', state: 'waiting', from: 'self',
    quotes: [{ text: one.claim, state: 'found' }], waiting: cell.id, entry: lookEntry(30 + one.n), item: '',
  });

  const waitingPage = (items: readonly WireItem[]) => ({
    ...loose,
    total: cells.length,
    offset: 0,
    trunks: trunk ? [{ ...trunk, rows: cells.filter((c) => c.trunk === trunk!.id).length }] : [],
    rows: cells.map((cell) => {
      const sources = cell.from.map((one) => source(one.n, one.title, one.author, items));
      return {
        id: cell.id, name: cell.name, why: cell.why, added_at: ago(20), near: cell.near, ...(cell.trunk ? { trunk: cell.trunk } : {}),
        sources, claims: cell.from.map((one, i) => ({ ...sentence(cell, one), item: sources[i]!.key })),
      };
    }),
  });

  const turn = (items: readonly WireItem[], text: string, topic: (typeof TOPICS)[number]) => {
    const id = `r9${String((made += 1)).padStart(9, '0')}`;
    before.set(id, { cells: [...cells], trunk, loose });
    all(items).unshift({ id, at: ago(0), by: 'user', can_undo: true, did: [{ what: 'add', topic, text }] });
    return { status: 200, body: { turn: id, topics: [topic.id] } };
  };

  const change = (sent: Change, items: readonly WireItem[]) => {
    if (sent.op === 'undo') {
      const row = all(items).find((one) => one.id === sent.turn);
      if (!row) return null;
      const was = before.get(row.id);
      if (was) ({ cells, trunk, loose } = was);
      row.can_undo = false;
      row.undone_at = ago(0);
      return { status: 200, body: { turn: `${row.id}u`, topics: row.did.map((one) => one.topic.id) } };
    }
    const cell = cells.find((one) => one.id === sent.id);
    if (sent.op === 'place' && cell) {
      const topic = TOPICS.find((one) => one.id === sent.to) ?? fresh(sent.name ?? cell.name, '咖啡');
      const done = turn(items, sent.name ? '新建主题' : `归入「${cell.name}」`, topic);
      cells = cells.filter((one) => one !== cell);
      return done;
    }
    if (sent.op === 'remove' && (cell || sent.id === trunk?.id)) {
      const done = turn(items, '移出待归类', cell?.near[0] ?? TOPICS[0]!);
      if (cell) cells = cells.filter((one) => one !== cell);
      else trunk = null;
      return done;
    }
    const placed = changeLoose(loose, sent);
    if (placed) {
      const done = turn(items, placed.text, TOPICS[0]!);
      loose = placed.left;
      return done;
    }
    const offered = trunk;
    if (sent.op === 'accept' && offered && sent.id === offered.id) {
      const done = turn(items, `新增主干「${sent.name}」`, fresh(sent.name ?? offered.name));
      // 等着它的几项放回去重新归，不在待归类里了
      cells = cells.filter((one) => one.trunk !== offered.id);
      trunk = null;
      return done;
    }
    return null;
  };

  return function answer(method: string, path: string, query: URLSearchParams, items: readonly WireItem[], sent?: string) {
    if (method === 'POST' && path === KNOWLEDGE_CHANGE_PATH) return change(JSON.parse(sent || '{}') as Change, items);
    if (method !== 'GET') return null;
    if (path === KNOWLEDGE_WAITING_PATH) return { status: 200, body: waitingPage(items) };
    if (path !== KNOWLEDGE_RECENT_PATH) return null;
    const offset = Number(query.get('offset') ?? 0), limit = Number(query.get('limit') ?? 200), held = all(items);
    return { status: 200, body: { total: held.length, offset, rows: held.slice(offset, offset + limit) } };
  };
}
