// 假外框的「一条收藏拆出了什么」里一句一句的说法（GET /v1/knowledge/item 的 says）：长到树上的、没长上去的。字全是编的。
// 页面地址写 ?kbgrown=14x99：每条收藏都拆出九十九句、长进十四个主题，看主题多、句子多时怎么排。
import { entryAt } from './fakeLibrary';
import { CLAIMS, directionRef, DIRECTIONS, LINES, LONG_QUOTE } from './fakeLibraryWords';

export interface FakeSay {
  id: string;
  text: string;
  state: 'pending' | 'settled' | 'waiting' | 'skipped';
  topic?: string;
  mark?: string;
  waiting?: string;
  why?: string;
}

const MARKS = ['single', 'confirmed', 'single', 'opinion', 'missing', 'single', 'disputed', 'confirmed', 'outdated', 'wrong'] as const;

export const sayIn = (topic: string, id: string, text: string, mark: string): FakeSay => ({ id, text, state: 'settled', topic, mark });

const idOf = (n: number) => `c9${String(n).padStart(9, '0')}`;
/** 长短错开：一行的、两三行的都有 */
const textOf = (n: number) => {
  const text = CLAIMS[n % CLAIMS.length]!;
  return n % 7 === 3 ? `${text}；${LONG_QUOTE}` : n % 3 === 1 ? `${text}。${LINES[n % LINES.length]}` : text;
};
/** 长进这个主题的几句 */
export const settledSays = (topic: string, count: number, from = 0) =>
  Array.from({ length: count }, (_, i) => sayIn(topic, idOf(from + i), textOf(from + i), MARKS[(from + i) % MARKS.length]!));

/** 没长上去的几句：AI 说了为什么的、用户自己移除的、在待归类里的、还没轮到归的 */
export const straySays = (): FakeSay[] => [
  { id: idOf(901), text: '这张表印成杯垫，一套卖三十九块', state: 'skipped', why: '只是自家的定价，照着做不了什么' },
  { id: idOf(902), text: '两个人喝，豆子和水都加一倍', state: 'skipped' },
  { id: idOf(903), text: '教程的结尾只留一个动作，照着做的人最多', state: 'waiting', waiting: 'w0000000003' },
  { id: idOf(904), text: '一张表撑得起一篇，字越少转得越多', state: 'pending' },
];

/** 归进主题里的几句（哪一句 → 哪个主题），和每一回归的是哪一句 */
const placed = new Map<string, { id: string; name: string }>(), turns = new Map<string, string>();

/** 没上树的一句归入一个主题，和撤销它；别的改动回 null */
export function placeSay(raw: string | undefined, topics: readonly { id: string; name: string }[]) {
  const sent = JSON.parse(raw || '{}') as { op?: string; id?: string; to?: string; turn?: string };
  const back = sent.op === 'undo' ? turns.get(sent.turn ?? '') : undefined;
  if (back) {
    placed.delete(back);
    return { status: 200, body: { turn: 'r0000009999', topics: [] } };
  }
  const to = topics.find((one) => one.id === sent.to);
  if (sent.op !== 'place' || !sent.id?.startsWith('c9') || !to) return null;
  const turn = `r${String(9000 + turns.size).padStart(10, '0')}`;
  turns.set(turn, sent.id);
  placed.set(sent.id, { id: to.id, name: to.name });
  return { status: 200, body: { turn, topics: [to.id] } };
}

/** 归进去了的几句，写成长在树上的；主题名单里没有的补上 */
export function withPlaced<T extends { id: string }>(says: readonly FakeSay[], topics: readonly T[]) {
  const now = says.map((one) => (placed.has(one.id) ? sayIn(placed.get(one.id)!.id, one.id, one.text, 'single') : one));
  const fresh = [...placed.values()].filter((to, i, all) => !topics.some((one) => one.id === to.id) && all.findIndex((one) => one.id === to.id) === i);
  return { says: now, topics: [...topics, ...fresh.map((one) => ({ ...one, path: [], claims: 1 }))] };
}

/** 一句都还没归：没轮到、没归成 */
export const pendingSays = (count: number): FakeSay[] => Array.from({ length: count }, (_, n) => ({ id: idOf(n), text: textOf(n), state: 'pending' }));

/** 地址里要的「几个主题 x 几句」；没写的是 null */
export function grownAsked(topics: readonly { id: string; name: string }[]) {
  const asked = /^(\d+)x(\d+)$/.exec(new URLSearchParams(globalThis.location?.search ?? '').get('kbgrown') ?? '');
  if (!asked) return null;
  const into = topics.slice(0, Number(asked[1])), many = Number(asked[2]);
  // 排在前面的主题分得多：后面的慢慢少下去
  const homes = Array.from({ length: many }, (_, n) => Math.floor((n / many) ** 1.6 * into.length));
  const counts = into.map((_, i) => homes.filter((home) => home === i).length);
  const says = into.flatMap((topic, i) => settledSays(topic.id, counts[i]!, homes.indexOf(i)));
  const others = [entryAt(DIRECTIONS[1]!, 0), entryAt(DIRECTIONS[1]!, 1), entryAt(DIRECTIONS[4]!, 0)];
  return {
    verdict: '大意可信，一处别照做',
    entries: [
      { ...entryAt(DIRECTIONS[0]!, 20), direction: directionRef(DIRECTIONS[0]!) },
      ...others.map((one, i) => ({ ...one, direction: directionRef(DIRECTIONS[i < 2 ? 1 : 4]!) })),
    ],
    none: [],
    topics: into.map(({ id, name }, i) => ({ id, name, path: [], claims: counts[i]! })).filter((one) => one.claims),
    waiting: 1,
    says: [...says, ...straySays()],
  };
}
