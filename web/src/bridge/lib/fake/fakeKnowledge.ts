// 假外框的知识库树：照后台回的样子编一棵够大的树（四个主干、几十个主题），题目全是编的日常小事。
import { KNOWLEDGE_BRANCH_PATH, KNOWLEDGE_CHANGE_PATH, KNOWLEDGE_ORIGINAL_PATH, KNOWLEDGE_TOPIC_PATH, KNOWLEDGE_TREE_PATH } from '../knowledge/api';
import type { WireItem } from '../protocol';
import { sayIn, straySays } from './fakeGrown';
import { answerChange, heldTopic } from './fakeKnowledgeChange';
import { LATELY, placeId, topicNamed } from './fakeKnowledgeNames';
import { FAKE_KINDS, shapeOf, type Below, type FakeKind } from './fakeKnowledgeShapes';
import { fakeTopicPage, wholeAsked } from './fakeKnowledgeTopic';
import { answerLibrary } from './fakeLibrary';
import { directionRef, DIRECTIONS } from './fakeLibraryWords';
import { loosePage } from './fakeLoose';
import { fakeOriginal, type OpenTopic } from './fakeOriginals';
import { fakeRecords } from './fakeRecords';

/** 存下的时间分成几组：八个星期 */
const WEEKS = ['11-02', '11-09', '11-16', '11-23', '11-30', '12-07', '12-14', '12-21'].map((day) => `2026-${day}`);

const DAY = 86400000;
const NOW = Date.parse('2026-12-23T09:00:00Z');
/** 主题到这么多，树上只给数、不列名字（后台那边是 listLimit） */
const LIST_LIMIT = 400;

/** 页面地址里要的是哪棵（检查里换着看） */
function kindAsked(): FakeKind {
  const kind = new URLSearchParams(globalThis.location?.search ?? '').get('kbtree');
  return FAKE_KINDS.find((one) => one === kind) ?? 'usual';
}

/** 编一棵 */
function build(kind: FakeKind, full: boolean) {
  let made = 0;
  let step = 0;
  /** 每回要一个，顺序固定，每次开都一样 */
  const roll = (below: number) => (step = (step * 137 + 71) % 1009) % below;
  const id = (name: string) => placeId(name, ++made);
  const heaped = WEEKS.map(() => ({ items: 0, loose: 0 }));

  const topic = (name: string) => {
    const rolled = 1 + roll(roll(5) === 0 ? 12 : 5);
    const usual = roll(8) === 0 ? 7 : roll(WEEKS.length);
    const newest = LATELY.includes(name) ? WEEKS.length - 1 : usual;
    const heaps = new Map<number, number>();
    const add = (heap: number) => {
      heaps.set(heap, (heaps.get(heap) ?? 0) + 1);
      heaped[heap]!.items++;
    };
    for (let i = 0; i < rolled; i++) add(Math.max(0, newest - roll(3)));
    // 最近更新里说补进了这几个主题：近三周每周都有它的收藏，点中哪一回，树上都有一根线从那天亮过来
    if (LATELY.includes(name)) for (let heap = newest - 2; heap <= newest; heap++) if (!heaps.has(heap)) add(heap);
    const items = [...heaps.values()].reduce((sum, many) => sum + many, 0);
    const at = Math.min(NOW - roll(20) * 3600000, Date.parse(`${WEEKS[newest]}T08:00:00Z`) + roll(3) * DAY);
    return {
      id: id(name), name, items, facets: 1 + roll(3), written: roll(4) !== 0, updated_at: new Date(at).toISOString(),
      heaps: [...heaps].sort((a, b) => a[0] - b[0]),
    };
  };

  type Made = Record<string, unknown> & { topics: number; items: number; updated_at: string };
  const place = (name: string, below: Below | string | readonly string[], depth: number): Made => {
    const self = { id: id(name), kind: ['trunk', 'branch', 'twig'][depth]!, name };
    const names = typeof below === 'string' ? below.split(' ') : Array.isArray(below) ? (below as readonly string[]) : null;
    const list = names ? names.map(topic) : [];
    const children = names ? [] : Object.entries(below as Below).map(([child, under]) => place(child, under, depth + 1));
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

  const trunks = Object.entries(shapeOf(kind)).map(([name, below]) => place(name, below, 0));
  const flat: ReturnType<typeof topic>[] = [];
  const walk = (node: Record<string, unknown>) => {
    flat.push(...(node.list as ReturnType<typeof topic>[]));
    (node.children as Record<string, unknown>[]).forEach(walk);
  };
  trunks.forEach(walk);
  const asked = new URLSearchParams(globalThis.location?.search ?? '');
  const split = kind === 'none' ? Number(asked.get('kbsplit') ?? 0) : 0;
  if (kind === 'none') {
    // 还一个主题都没有：土里排的是整个收藏（?kbsaved=0 是一条都没收过）；拆过的（?kbsplit=5）从最近那一周往前数
    const saved = asked.get('kbsaved') === '0' ? [] : [12, 30, 24, 52, 40, 72];
    heaped.splice(0, heaped.length, ...saved.map((many) => ({ items: many, loose: many })));
    for (let left = split, at = heaped.length - 1; left > 0 && at >= 0; left--, at -= at ? 1 : 0) heaped[at]!.loose--;
  } else {
    heaped.at(-1)!.loose = 4;
    heaped.at(-1)!.items += 4;
  }
  const items = heaped.reduce((sum, one) => sum + one.items, 0);
  // 每个分支从哪几组点流来几条，直接挂着主题的主干也有自己的一份：后台不管列不列名字都给
  const flows: { node: string; heap: number; items: number }[] = [];
  const listed = (node: Record<string, unknown>): ReturnType<typeof topic>[] =>
    [...((node.list ?? []) as ReturnType<typeof topic>[]), ...(node.children as Record<string, unknown>[]).flatMap(listed)];
  for (const trunk of trunks) {
    for (const branch of [{ ...trunk, children: [] }, ...(trunk.children as Record<string, unknown>[])]) {
      const shares = new Map<number, number>();
      for (const one of listed(branch)) for (const [heap, many] of one.heaps) shares.set(heap!, (shares.get(heap!) ?? 0) + many!);
      for (const [heap, many] of shares) flows.push({ node: branch.id as string, heap, items: many });
    }
  }
  // 主题太多：不列名字
  if (flat.length >= LIST_LIMIT && !full) {
    const strip = (node: Record<string, unknown>) => {
      delete node.list;
      (node.children as Record<string, unknown>[]).forEach(strip);
    };
    trunks.forEach(strip);
  }
  return {
    totals: {
      items, entries: kind === 'none' ? split * 2 : items * 2, topics: flat.length, written: flat.filter((one) => one.written).length,
      // 近七天更新过几个
      recent: flat.filter((one) => NOW - Date.parse(one.updated_at) < 7 * DAY).length,
    },
    waiting: kind === 'none' && !split ? 0 : asked.has('kbloose') ? 6 : 3,
    recent: [...flat]
      .sort((a, b) => b.updated_at.localeCompare(a.updated_at))
      .slice(0, 4)
      .map(({ id, name, items, written, updated_at }) => ({ id, name, items, written, updated_at })),
    trunks,
    river: { grain: 'week', heaps: WEEKS.slice(WEEKS.length - heaped.length).map((start, i) => ({ start, ...heaped[i]! })), flows },
  };
}

const built = new Map<string, ReturnType<typeof build>>();
/** 整棵树；full 是真时主题再多也带着名单（一层的页要从里面取）。同一棵只编一回：编三千个主题要好几毫秒，量网页快慢时不能算进去 */
export function fakeTree(kind: FakeKind = kindAsked(), full = false) {
  const key = `${kind} ${full}`;
  const tree = built.get(key) ?? build(kind, full);
  built.set(key, tree);
  return tree;
}
// 量快慢用的那棵，页面一开就编好
if (kindAsked() === 'huge') [false, true].forEach((full) => fakeTree('huge', full));

type Place = ReturnType<typeof build>['trunks'][number];
type Held = { id: string; name: string; items: number; written: boolean; updated_at: string; facets: number };

/**
 * ?kbunder=1：一处的主题五个一组，第二个归在头一个下面、第三个归在第二个下面；一层的页上只列没归在别人下面的，名字写在上面那一行里。
 * 回这一处每个主题的上一页
 */
function nested(topics: readonly Held[]): Map<string, Held> {
  if (!new URLSearchParams(globalThis.location?.search ?? '').has('kbunder')) return new Map();
  return new Map(topics.flatMap((one, i) => (i % 5 === 1 || i % 5 === 2 ? [[one.id, topics[i - 1]!]] : [])));
}

/** 归在一个主题下面的几页；「手冲发酸怎么调」下面多两页，其中一页名字里带着它的名字 */
function belowOf(topic: Held, above: ReadonlyMap<string, Held>, all: readonly Held[]) {
  const own = all.filter((one) => above.get(one.id) === topic).map(({ id, name }) => ({ id, name }));
  if (!above.size || topic.id !== topicNamed('手冲发酸怎么调').id) return own;
  return [...own, topicNamed('浅烘怎么冲'), { ...topicNamed('手冲发酸怎么调的几个例子'), short: '几个例子' }];
}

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
  const found = find(fakeTree(kindAsked(), true).trunks as Place[], id);
  if (!found) return null;
  const { place, path } = found;
  const node = ({ id, kind, name, topics, items, updated_at }: Place) => ({ id, kind, name, topics, items, updated_at });
  // 和后台一样：最近更新的在前
  const newest = (topics: Held[]) => [...topics].sort((a, b) => b.updated_at.localeCompare(a.updated_at)).slice(0, rows);
  const group = (from: Place, topics: Held[]) => {
    const above = nested(topics), heads = topics.filter((one) => !above.has(one.id));
    const rowOf = (topic: Held, at: number) => {
      const below = belowOf(topic, above, topics), doubts = above.size && at % 3 === 1 ? { doubts: at + 1 } : {};
      return { ...row(topic, at), ...doubts, ...(below.length ? { below } : {}) };
    };
    return { node: node(from), topics: heads.length, rows: newest(heads).map(rowOf) };
  };
  const own = place.list as Held[];
  return {
    node: node(place),
    path: path.map(({ id, name }) => ({ id, name })),
    groups: [...(own.length ? [group(place, own)] : []), ...(place.children as Place[]).map((child) => group(child, under(child)))],
  };
}

/** 一个主题挂在哪：它自己和上面几层 */
function findTopic(places: readonly Place[], id: string, above: Place[] = []): { held: Held; path: Place[] } | null {
  for (const place of places) {
    const path = [...above, place];
    const held = (place.list as Held[]).find((one) => one.id === id);
    if (held) return { held, path };
    const below = findTopic(place.children as Place[], id, path);
    if (below) return below;
  }
  return null;
}

/** 树上的一处和一个主题都带着号和名字 */
const named = (one: object) => ({ id: (one as Held).id, name: (one as Held).name });

/** 整棵树上的主题：一句话、挂在哪几层下面（在知识库里找用） */
export interface EveryTopic {
  id: string;
  name: string;
  line?: string | undefined;
  path: { id: string; name: string }[];
}

export function everyTopic(): EveryTopic[] {
  const from = (place: Place, above: Place[]): EveryTopic[] => {
    const path = [...above, place];
    const own = (place.list as Held[]).map((one) => ({ ...named(one), line: row(one, 0).line, path: path.map(named) }));
    return [...own, ...(place.children as Place[]).flatMap((child) => from(child, path))];
  };
  return (fakeTree(kindAsked(), true).trunks as Place[]).flatMap((trunk) => from(trunk, []));
}

function fakeTopic(id: string, items: readonly WireItem[]) {
  const found = findTopic(fakeTree(kindAsked(), true).trunks as Place[], id);
  const loose = found ? undefined : loosePage(id);
  if (loose) {
    const { above, under } = loose;
    const near = { path: [], siblings: [], above: above.map(named), below: under.map(named) };
    return fakeTopicPage({ ...loose, ...near, written: true, updated_at: new Date(NOW).toISOString() }, items);
  }
  if (!found) return null;
  const all = found.path.at(-1)!.list as Held[], up = nested(all), above: Held[] = [];
  for (let at = up.get(id); at; at = up.get(at.id)) above.unshift(at);
  const near = up.size ? { above: above.map(named), below: belowOf(found.held, up, all) } : {};
  return fakeTopicPage({ ...found.held, ...near, path: found.path.map(named), siblings: all.filter((one) => one.id !== id).map(named) }, items);
}

/** 主题移过去以后挂在哪几层下面 */
function pathTo(node: string) {
  const found = find(fakeTree(kindAsked(), true).trunks as Place[], node);
  return found ? [...found.path, found.place].map((one) => ({ id: String(one.id), name: String(one.name) })) : [];
}

/** 改过名的主干、分支：每一回之前叫什么，撤回用 */
const renamed = new Map<string, { id: string; name: string }>();

/** 给主干、分支改名，或者撤回一回；不是这种改动回 null */
function rename(body: string | undefined): { status: number; body: unknown } | null {
  const change = JSON.parse(body ?? '{}') as { op?: string; id?: string; field?: string; text?: string; turn?: string };
  const to = change.op === 'undo' ? renamed.get(change.turn ?? '') : change.op === 'edit' && change.field === 'name' && { id: change.id!, name: change.text! };
  if (!to) return null;
  const places = [false, true].flatMap((full) => find(fakeTree(kindAsked(), full).trunks as Place[], to.id)?.place ?? []);
  if (!places.length) return null;
  const turn = `r8${String(renamed.size + 1).padStart(9, '0')}`;
  renamed.set(turn, { id: to.id, name: places[0]!.name as string });
  for (const place of places) Object.assign(place, { name: to.name });
  return { status: 200, body: { turn, topics: [] } };
}

const records = fakeRecords();
/** 最近打开的主题：看一条收藏的原文时，查过哪几句照它来 */
let opened: OpenTopic | null = null;

/** 几样东西齐全的那一副，一个主题都没打开过时算树上头一个：直接开一条收藏也有总评 */
const asked = (items: readonly WireItem[]) => opened ?? (wholeAsked() ? (fakeTopic(everyTopic()[0]?.id ?? '', items) as unknown as OpenTopic | null) : null);

/** 收藏那头问的：这一条拆出了什么、总评是什么、有几句长在那个主题里。那个主题没引着它的没有 */
export function grownBefore(key: string, items: readonly WireItem[]) {
  const topic = asked(items), whole = topic && fakeOriginal(key, topic);
  if (!whole) return null;
  // 一句一句照依据里的来：号是条目里那一句的，点了在主题页上找得到它
  const own = topic.claims.flatMap((claim) =>
    claim.supports.filter((one) => one.item === key).map((one) => sayIn(topic.id, one.claim, claim.text, one.fault ?? claim.mark)));
  const says = [...own, ...straySays()], { id, name } = topic;
  const entries = whole.entries.map((one) => ({ id: one.id, title: one.title, direction: directionRef(DIRECTIONS['on_tree' in one ? 0 : 1]!) }));
  return { verdict: whole.entries[0]!.verdict, entries, topics: [{ id, name, path: [], claims: own.length }], says };
}

/** 不是知识库的路回 null（在知识库里找在 fakeFind.ts） */
export function answerKnowledge(
  method: string,
  path: string,
  query = new URLSearchParams(),
  items: readonly WireItem[] = [],
  body?: string,
  /** 树上的名字变了，说一声 */
  changed?: () => void,
): { status: number; body: unknown } | null {
  const named = method === 'POST' && path === KNOWLEDGE_CHANGE_PATH ? rename(body) : null;
  if (named) {
    changed?.();
    return named;
  }
  const kept = records(method, path, query, items, body);
  if (kept) return kept;
  const library = answerLibrary(method, path, query, items, body, changed);
  if (library) return library;
  if (method === 'POST' && path === KNOWLEDGE_CHANGE_PATH) return answerChange(body, pathTo);
  if (method !== 'GET') return null;
  if (path === KNOWLEDGE_TREE_PATH) return { status: 200, body: fakeTree() };
  if (path === KNOWLEDGE_TOPIC_PATH) {
    const id = query.get('id') ?? '';
    const topic = heldTopic(id, () => fakeTopic(id, items));
    if (topic) opened = topic as unknown as OpenTopic;
    return topic ? { status: 200, body: topic } : { status: 404, body: { error: '找不到这个主题，可能已被删除' } };
  }
  if (path === KNOWLEDGE_ORIGINAL_PATH) {
    const topic = asked(items), whole = topic && fakeOriginal(query.get('key') ?? '', topic);
    return whole ? { status: 200, body: whole } : { status: 404, body: { error: '找不到这条收藏' } };
  }
  if (path !== KNOWLEDGE_BRANCH_PATH) return null;
  const page = fakeBranch(query.get('id') ?? '', Number(query.get('rows') ?? 6));
  return page ? { status: 200, body: page } : { status: 404, body: { error: '找不到这个分支，可能已被删除' } };
}
