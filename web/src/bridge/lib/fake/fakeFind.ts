// 假外框的「在知识库里找」。按字：名字、说法、标题里有这句话里连着的两个字；按含义：再加上最像的那个主题同一处的别的几个、它们的说法、知识点里别的几条。
// 页面地址写 ?kbfind=thinking 模型还没起好（先回按字的，带 wait 再问才按含义），=paused 同一样、还说谁让了路，=words 只按字，=failed 头一回没要到，
// =near 最像的也说不准是不是，=struck 找得到两句不算数了的（和 ?kbpage=rows 那一页上划掉的是同两句）。
// 回得多慢归 pace：knowledgeFind 是问一回，knowledgeModel 是等模型起好；检查里停得住。
import { KNOWLEDGE_FIND_PATH } from '../knowledge/api';
import { everyTopic, type EveryTopic } from './fakeKnowledge';
import { topicNamed } from './fakeKnowledgeNames';
import { ROWS, ROWS_SAID } from './fakeKnowledgeRows';
import { SAID, type PageScript, type Said } from './fakeKnowledgeTopic';
import { entryAt, topicsOf } from './fakeLibrary';
import { directionRef, DIRECTIONS, LINES, TITLES } from './fakeLibraryWords';
import { pause } from './pace';

/** 主题页里那八句（fakeKnowledgeTopic.ts），这里各归一个主题 */
const ABOUT = [
  '手冲发酸怎么调', '手冲发酸怎么调', '水温多少合适', '水温多少合适', '粉水比从几开始', '闷蒸要不要做', '手冲发酸怎么调', '豆子放多久还能喝',
];
type PastScript = NonNullable<PageScript['past']>[number];
/** 按含义找时条目凑到这么多 */
const ENTRIES = 10;

const kindAsked = () => new URLSearchParams(globalThis.location?.search ?? '').get('kbfind');
let failed = false;

/** 知识点里拆出的话一句都没长上树的那一份 */
const OFF_TREE = 16;
const entries = DIRECTIONS.flatMap((d) =>
  [...TITLES[d.use].keys(), ...(d.use === 'look' ? [OFF_TREE] : [])].map((i) => ({
    ...entryAt(d, i), summary: LINES[i % LINES.length]!, direction: directionRef(d), topics: d.use === 'look' ? topicsOf(d, i) : [],
  })),
);
const claims = SAID.map(({ id, text, mark }, i) => ({ id, text, mark, topic: topicNamed(ABOUT[i]!) }));

/** 一句话里连着的两个字，一处一对；只打了一个字就是它 */
function pairs(q: string): string[] {
  const chars = [...q.toLowerCase()].filter((one) => !/[\s，。、？！,.?!]/.test(one));
  return chars.length < 2 ? chars : chars.slice(1).map((one, i) => chars[i]! + one);
}

/** 对上得多的在前，一处都没对上的不要 */
function matching<T>(rows: readonly T[], textOf: (row: T) => string, keys: readonly string[]): T[] {
  const scored = rows.map((row) => ({ row, hits: keys.filter((key) => textOf(row).toLowerCase().includes(key)).length }));
  return scored.filter(({ hits }) => hits > 0).sort((a, b) => b.hits - a.hits).map(({ row }) => row);
}

function byWords(q: string, topics: readonly EveryTopic[]) {
  const keys = pairs(q);
  const there = new Set(topics.map((one) => one.id));
  return {
    topics: matching(topics, (one) => one.name, keys),
    // 树上没有那个主题，就没有它的说法
    claims: matching(claims.filter((one) => there.has(one.topic.id)), (one) => one.text, keys),
    entries: matching(entries, (one) => one.title, keys),
  };
}

function byMeaning(q: string, topics: readonly EveryTopic[]) {
  const found = byWords(q, topics);
  const home = found.topics[0]?.path.at(-1)?.id;
  if (!home) return found;
  const beside = <T extends { id: string }>(rows: readonly T[], more: readonly T[]) => {
    const held = new Set(rows.map((one) => one.id));
    return [...rows, ...more.filter((one) => !held.has(one.id))];
  };
  const near = beside(found.topics, topics.filter((one) => one.path.at(-1)?.id === home));
  const known = new Set(near.map((one) => one.id));
  return {
    topics: near,
    claims: beside(found.claims, claims.filter((one) => known.has(one.topic.id))),
    entries: beside(found.entries, entries).slice(0, Math.max(ENTRIES, found.entries.length)),
  };
}

const struckOf = ({ id, text, state, until, why }: PastScript, now?: Said) => ({
  id, text, mark: 'single', topic: topicNamed('水温多少合适'),
  struck: { state, ...(until ? { until } : {}), why, ...(now ? { now: { id: now.id, text: now.text, mark: now.mark } } : {}) },
});

/** 换成了新的那句在前，没有换成别的那句在后 */
function withStruck<T extends { topics: readonly unknown[]; claims: readonly unknown[] }>(found: T): T {
  const [changed, , ended] = ROWS.past!;
  return { ...found, claims: [struckOf(changed!, ROWS_SAID[0]), struckOf(ended!), ...found.claims] };
}

function found(query: URLSearchParams): { status: number; body: unknown } {
  const [q, kind, topics] = [query.get('q') ?? '', kindAsked(), everyTopic()];
  if (query.get('words') === '1' || kind === 'words') return { status: 200, body: { ...byWords(q, topics), words_only: true } };
  if (kind === 'failed' && !failed) {
    failed = true;
    return { status: 500, body: { error: '知识库正在整理，稍后再试' } };
  }
  if (kind === 'struck') return { status: 200, body: withStruck(byMeaning(q, topics)) };
  if (kind === 'near') return { status: 200, body: { ...byMeaning(q, topics), near: true } };
  if ((kind !== 'thinking' && kind !== 'paused') || query.get('wait') === '1') return { status: 200, body: byMeaning(q, topics) };
  return { status: 200, body: { ...byWords(q, topics), thinking: true, ...(kind === 'paused' ? { paused: '转写' } : {}) } };
}

/** 不是这条路回 null */
export function answerFind(method: string, path: string, query: URLSearchParams): Promise<{ status: number; body: unknown }> | null {
  if (method !== 'GET' || path !== KNOWLEDGE_FIND_PATH) return null;
  return pause(query.get('wait') === '1' ? 'knowledgeModel' : 'knowledgeFind').then(() => found(query));
}
