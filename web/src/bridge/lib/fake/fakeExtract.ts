// 假外框的拆解（后台那边是 /v1/knowledge/extract…，样例 app/Tests/Samples/knowledge/extract.json）：
// 小窗问勾哪几样、开始、进度自己一步步往下走、停下和重试、读不懂时 AI 的原话、一条收藏拆出了什么。
// 假装的：先照默认勾长到知识树的那一样，想一下再加「提示词」；一件活拆完归进知识树上现成的一个主题，等一下、把那一页写完才算做完。
// 检查照 __fakeShell.extract 摆：先不先说在想、开不了始的话、下一件出什么岔子。
import type { WireItem } from '../protocol';
import type { FakeReply } from './fakePages';
import { everyTopic, fakeTree, grownBefore } from './fakeKnowledge';
import { grownAsked, pendingSays, placeSay, settledSays, straySays, withPlaced } from './fakeGrown';
import { KNOWLEDGE_CHANGE_PATH } from '../knowledge/api';
import { isRemoved } from './fakeLibrary';
import { directionRef, DIRECTIONS } from './fakeLibraryWords';
import { retryWriting } from './fakeKnowledgeChange';
import { later } from './pace';

export interface FakeJob {
  id: string;
  key: string;
  title: string;
  directions: string[];
  state: 'queued' | 'reading' | 'splitting' | 'settling' | 'done' | 'failed' | 'canceled';
  at: string;
  ahead?: number;
  doing?: string;
  waits?: string;
  until?: string;
  why?: string;
  made?: { direction: string; entries: number; says?: number }[];
  missed?: { direction: string; why: string; heard: boolean }[];
  dropped?: { direction: string; text: string; why: string }[];
  grew?: { topic: { id: string; name: string }; did: string }[];
  waiting?: number;
  unplaced?: { entries: number; why: string; until?: string };
}

export interface FakeExtractControls {
  /** 头一回问勾哪几样时，先说在想 */
  thinking: boolean;
  suggested: string[];
  why: string | null;
  note: string | null;
  /** 写上字就开不了始 */
  cannot: string | null;
  /** 下一件开始的活：照常做完、拆到一半读不懂、整队停住（没选模型）、拆成了可有几份没归进知识树 */
  next: 'done' | 'failed' | 'stuck' | 'unplaced';
  /** 现在的进度，新的在前 */
  jobs: FakeJob[];
  /** 每一回开始发来的 */
  started: { keys: string[]; directions: string[] }[];
  /** 直接换上这一批进度，推一声（摆「三十条里两条没成」那种场面） */
  put(jobs: FakeJob[]): void;
}

export interface FakeExtractHooks {
  items(): readonly WireItem[];
  /** 知识库变了：推一声 */
  push(ids: string[]): void;
  /** 开着自动读取时，这几条里没读过的几条 */
  unread(keys: readonly string[]): number;
}

const NO_MODEL = '未选择模型，请在设置的「AI 功能」中为「知识库拆解」选择';
/** 拆成一句句说法、长到树上的那个方向，一条收藏拆出这么多句；六句长上去了 */
const SETTLES = DIRECTIONS[0]!.id, SAYS = 9, GREW = 6;

const keyOf = (item: WireItem) => `${item.source}/${item.source_id}`;

/** 树上现成的第一个主题：拆完长进去的就是它，点「查看」去得了 */
function someTopic(places: readonly { list?: unknown; children?: unknown }[]): { id: string; name: string } | null {
  for (const place of places) {
    const [first] = (place.list ?? []) as { id: string; name: string }[];
    if (first) return { id: first.id, name: first.name };
    const below = someTopic((place.children ?? []) as { list?: unknown; children?: unknown }[]);
    if (below) return below;
  }
  return null;
}

export function fakeExtract(hooks: FakeExtractHooks) {
  // 任务号每开一页从别处起：后台的号不重样，「看过了」记在浏览器里，重开一页不能撞上上一页的
  let made = Math.floor(Math.random() * 1e8) * 10;
  const controls: FakeExtractControls = {
    thinking: true,
    suggested: ['d0000000001', 'd0000000002'],
    why: '讲了能照做的步骤，还给了一段能直接用的提示词',
    note: null,
    cannot: null,
    next: 'done',
    jobs: [],
    started: [],
    put(jobs) {
      controls.jobs = jobs;
      hooks.push(jobs.map((job) => job.id));
    },
  };
  const patch = (id: string, over: Partial<FakeJob>) => {
    controls.jobs = controls.jobs.map((job) => (job.id === id ? { ...job, ...over } : job));
    hooks.push(over.state === 'done' ? [id, 'e0000000000'] : [id]);
  };
  const live = (id: string) => {
    const job = controls.jobs.find((one) => one.id === id);
    return job && job.state !== 'canceled' ? job : null;
  };
  /** 一步一步往下走：每一步隔一会儿，停下了就不走了 */
  const walk = (id: string, steps: (() => Partial<FakeJob>)[]) => {
    const [step, ...rest] = steps;
    if (!step) return;
    later('extract', () => {
      if (!live(id)) return;
      patch(id, step());
      walk(id, rest);
    });
  };
  const run = (id: string, directions: string[], outcome: FakeExtractControls['next']) => {
    if (outcome === 'stuck') return walk(id, [() => ({ state: 'queued', why: NO_MODEL, ahead: 0 })]);
    const splitting = directions.map((doing) => () => ({ state: 'splitting' as const, doing, ahead: 0 }));
    if (outcome === 'failed') {
      const missed = directions.map((direction) => ({ direction, why: '无法识别 AI 的回复', heard: true }));
      return walk(id, [() => ({ state: 'reading', ahead: 0 }), ...splitting.slice(0, 1), () => ({ state: 'failed', why: '无法识别 AI 的回复', missed })]);
    }
    const settles = directions.includes(SETTLES);
    const topic = settles ? someTopic(fakeTree(undefined, true).trunks as { list?: unknown; children?: unknown }[]) : null;
    const made = directions.map((direction, i) => (direction === SETTLES ? { direction, entries: 1, says: SAYS } : { direction, entries: 3 - (i % 3) }));
    // 和真后台一样：拆完先排着、归进去、等着写、写完那一页才算做完
    const settling = (over: Partial<FakeJob>) => () => ({ state: 'settling' as const, doing: undefined, waits: undefined, ...over });
    const placed = topic ? { grew: [{ topic, did: '补了一段水温，多了两条来源' }], waiting: 2 } : {};
    const settle = [settling({ made, waits: '等待归入知识树' }), settling({}), settling({ ...placed, waits: '已归入知识树，等待更新正文' }), settling({})];
    const left = { waits: undefined, unplaced: { entries: 2, why: '无法识别 AI 的回复' } };
    walk(id, [
      () => ({ state: 'reading', ahead: 0 }),
      ...splitting,
      ...(settles ? settle.slice(0, outcome === 'unplaced' ? 2 : 4) : []),
      () => ({ state: 'done', doing: undefined, made, ...(outcome === 'unplaced' ? left : {}) }),
    ]);
  };
  const start = (keys: string[], directions: string[]) => {
    controls.started.push({ keys, directions });
    const outcome = controls.next;
    controls.next = 'done';
    const fresh = keys.map((key, at): FakeJob => {
      const item = hooks.items().find((one) => keyOf(one) === key);
      const title = item?.lead.split('\n')[0]?.trim() || '（无文字）';
      return { id: `j${String(++made).padStart(10, '0')}`, key, title, directions, state: 'queued', at: '2026-12-23T09:00:00Z', ahead: at };
    });
    controls.jobs = [...[...fresh].reverse(), ...controls.jobs];
    setTimeout(() => hooks.push(fresh.map((job) => job.id)), 0);
    for (const job of fresh) run(job.id, directions, outcome);
    return fresh.map(({ id, key }) => ({ id, key }));
  };
  /** 知识库里本来就有的，加上做完的那几件：这一条拆出了什么 */
  const grown = (key: string) => {
    const before = grownAsked(everyTopic()) ?? grownBefore(key, hooks.items()), done = controls.jobs.filter((job) => job.key === key && job.state === 'done');
    const entries = done.flatMap((job) =>
      (job.made ?? []).flatMap((one) =>
        Array.from({ length: one.entries }, (_, n) => ({
          id: `e${one.direction.slice(-1)}${String(n).padStart(9, '0')}`,
          title: `${job.title.slice(0, 20)}（${n + 1}）`,
          direction: directionRef(DIRECTIONS.find((d) => d.id === one.direction) ?? DIRECTIONS[0]!),
        })),
      ),
    );
    const split = done.filter((job) => job.made?.some((one) => one.says));
    const topics = split.flatMap((job) => (job.grew ?? []).map((one) => ({ ...one.topic, path: [], claims: GREW })));
    const says = split.flatMap((job) => (job.grew ? [...settledSays(job.grew[0]!.topic.id, GREW), ...straySays().slice(0, SAYS - GREW)] : pendingSays(SAYS)));
    // 移出去的那一份，它的说法跟着走
    const all = [...(before?.entries ?? []), ...entries], kept = all.filter((one) => !isRemoved(one.id));
    const grows = kept.some((one) => 'on_tree' in one.direction);
    const now = withPlaced([...(before?.says ?? []), ...says], [...(before?.topics ?? []), ...topics]);
    return {
      ...(before?.verdict && kept.length ? { verdict: before.verdict } : {}),
      entries: kept,
      none: [],
      topics: grows ? now.topics : [],
      waiting: 0,
      ...(grows ? { says: now.says } : {}),
    };
  };
  const plan = (keys: string[], waited: boolean): FakeReply | Promise<FakeReply> => {
    const split: Record<string, number> = {}, had = keys.length === 1 ? grown(keys[0]!) : null;
    for (const one of had?.entries ?? []) split[one.direction.id] = (split[one.direction.id] ?? 0) + 1;
    const splitOf = ([direction, entries]: [string, number]) => ({ direction, entries, ...(direction === SETTLES ? { says: had?.says?.length ?? 0 } : {}) });
    const common = { split: Object.entries(split).map(splitOf), ...(controls.note ? { note: controls.note } : {}),
      ...(hooks.unread(keys) ? { unread: hooks.unread(keys) } : {}) };
    const first = controls.suggested.slice(0, 1);
    if (controls.cannot) return { status: 200, body: { checked: first, cannot: controls.cannot, ...common } };
    if (controls.thinking && !waited) return { status: 200, body: { checked: first, thinking: true, ...common } };
    const answer = { status: 200, body: { checked: controls.suggested, ...(controls.why ? { why: controls.why } : {}), ...common } };
    return waited ? new Promise((done) => later('extractPlan', () => done(answer))) : answer;
  };

  return {
    controls,
    answer(method: string, path: string, query: URLSearchParams, raw: string | undefined): FakeReply | Promise<FakeReply> | null {
      const placed = method === 'POST' && path === KNOWLEDGE_CHANGE_PATH ? placeSay(raw, everyTopic()) : null;
      if (placed) hooks.push(placed.body.topics.length ? placed.body.topics : ['r0000009999']);
      if (placed) return placed;
      if (!path.startsWith('/v1/knowledge/extract') && path !== '/v1/knowledge/item') return null;
      const sent = JSON.parse(raw || '{}') as { keys?: string[]; directions?: string[]; wait?: boolean; id?: string };
      if (method === 'GET') {
        if (path === '/v1/knowledge/item') return { status: 200, body: grown(query.get('key') ?? '') };
        if (path === '/v1/knowledge/extract') return { status: 200, body: { jobs: controls.jobs } };
        if (path === '/v1/knowledge/extract/heard') return { status: 200, body: { text: '好的，我来看看这条收藏。下面是我整理的几点：\n1. 先磨细一格\n2. ……' } };
        return null;
      }
      if (path === '/v1/knowledge/extract/plan') return plan(sent.keys ?? [], !!sent.wait);
      if (path === '/v1/knowledge/extract') {
        if (controls.cannot) return { status: 409, body: { error: controls.cannot } };
        return { status: 200, body: { jobs: start(sent.keys ?? [], sent.directions ?? []) } };
      }
      // 主题那一页点的重试：后台先收下，过一会儿写好了，那一页自己换成新的
      if (path === '/v1/knowledge/extract/retry' && sent.id?.startsWith('n')) {
        later('extract', () => {
          if (retryWriting(sent.id!)) hooks.push([]);
        });
        return { status: 200, body: { id: sent.id } };
      }
      const job = controls.jobs.find((one) => one.id === sent.id);
      if (!job) return { status: 404, body: { error: '找不到这件任务' } };
      if (path === '/v1/knowledge/extract/cancel') {
        patch(job.id, { state: 'canceled', doing: undefined, waits: undefined });
        return { status: 200, body: { id: job.id } };
      }
      if (path === '/v1/knowledge/extract/retry') {
        // 和真后台一样：还是原来那一件、原来的号
        const outcome = controls.next;
        controls.next = 'done';
        const settled = { grew: undefined, waiting: undefined, unplaced: undefined, waits: undefined, until: undefined };
        patch(job.id, { state: 'queued', why: undefined, made: undefined, missed: undefined, doing: undefined, ahead: 0, ...settled });
        run(job.id, job.directions, outcome);
        return { status: 200, body: { id: job.id } };
      }
      return null;
    },
  };
}
