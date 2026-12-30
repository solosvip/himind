// 「拆」：存到知识库的小窗、进度、试跑（后台的 /v1/knowledge/extract…，样例 app/Tests/Samples/knowledge/extract.json）。
// 没有的字段线上不出现。后台一状态一变只推一声 {"type":"kb","ids":["j…"]}，听到了再取一回进度。
import { count, flag, list, maybe, oneOf, record, text, time, withDefault, type Read } from './reader';
import { directionRef, saidState } from './entry';
import { standing } from './original';
import { kind, origin, ref } from './parts';

/** says：拆出来的都长在树上的那个方向，收下了几句。别的方向没有，以前拆的没记 */
const made = record({ direction: text, entries: count, says: maybe(count) });
export type ExtractMade = Read<typeof made>;

/** 没有可拆的、没拆成的：哪个方向、一句为什么 */
const skipped = record({ direction: text, why: text });
/** heard：AI 回了话、himind 读不懂，原话能点开看 */
const missed = record({ direction: text, why: text, heard: withDefault(flag, false) });
export type ExtractMissed = Read<typeof missed>;

/** 扔掉了哪一句、为什么。试跑回的不带方向 */
const dropped = record({ direction: maybe(text), text, why: text });
export type ExtractDropped = Read<typeof dropped>;

/** 长进了哪个主题、补了什么 */
const grew = record({ topic: ref, did: text });
export type ExtractGrew = Read<typeof grew>;

/** 拆出来了、没归进知识树的几份：为什么，几点自己再来（没有的等用户点重试） */
const unplaced = record({ entries: count, why: text, until: maybe(time) });
export type ExtractUnplaced = Read<typeof unplaced>;

export const extractState = oneOf('queued', 'reading', 'splitting', 'settling', 'done', 'failed', 'canceled');
export type ExtractState = Read<typeof extractState>;

/** 一件活：一条收藏照勾的几个方向拆 */
const job = record({
  id: text,
  key: text,
  title: text,
  directions: list(text),
  state: extractState,
  at: time,
  /** 排着时前面还有几件 */
  ahead: withDefault(count, 0),
  /** 正在拆哪个方向 */
  doing: maybe(text),
  /** 在等、自己会好的（「模型繁忙，稍后自动继续」），知道几点接着做的带 until。settling 带着它：还没轮到归这一件 */
  waits: maybe(text),
  until: maybe(time),
  /** queued、settling 带着：整队停在这里要用户改；failed 带着：没拆成；canceled 有时带：为什么停的 */
  why: maybe(text),
  made: withDefault(list(made), []),
  nothing: withDefault(list(skipped), []),
  missed: withDefault(list(missed), []),
  dropped: withDefault(list(dropped), []),
  /** 几张图不在这台电脑上，图里的字没看到 */
  unseen: withDefault(count, 0),
  /** 几段视频没有文字，里面说的没看到 */
  unheard: withDefault(count, 0),
  grew: withDefault(list(grew), []),
  /** 待归类几句 */
  waiting: maybe(count),
  unplaced: maybe(unplaced),
});
export type ExtractJob = Read<typeof job>;

export const jobs = record({ jobs: list(job) });
export const started = record({ jobs: list(record({ id: text, key: text })) });
export type ExtractStarted = Read<typeof started>;

/** 打开小窗：勾好了哪几样、一句为什么；thinking 是快速决策还没回来 */
export const plan = record({
  checked: list(text),
  thinking: withDefault(flag, false),
  why: maybe(text),
  /** 这条已经按哪几个方向拆过 */
  split: withDefault(list(made), []),
  /** 现在开不了始：一句话说为什么、去哪弄 */
  cannot: maybe(text),
  /** 能开始，但先让用户知道的一句 */
  note: maybe(text),
  /** 开着自动读取时：其中几条还没读过，能勾上「读进知识树」 */
  unread: withDefault(count, 0),
});
export type ExtractPlan = Read<typeof plan>;

/** 拆出的一句：长到了哪；没长上去的，为什么（用户自己移除的没有为什么） */
const say = record({
  id: text,
  text,
  state: saidState,
  /** 长进了哪个主题（topics 里的号） */
  topic: maybe(text),
  /** 他这一句站不站得住，和原文页上标的一样 */
  mark: maybe(standing),
  /** 在待归类里的哪一格 */
  waiting: maybe(text),
  why: maybe(text),
});
export type GrownSay = Read<typeof say>;

/** 一条收藏拆出了什么、长进了哪几个主题（/v1/knowledge/item） */
export const grown = record({
  /** 查证以后的总评；没查证过的是 null */
  verdict: maybe(text),
  entries: list(record({ id: text, title: text, direction: directionRef })),
  none: withDefault(list(record({ direction: directionRef, why: text })), []),
  /** claims：有几句长在那儿 */
  topics: withDefault(list(record({ id: text, name: text, claims: withDefault(count, 0) })), []),
  /** 待归类几句 */
  waiting: withDefault(count, 0),
  /** 一句一句，照在条目里的先后。不沉淀的方向拆出的不在里面 */
  says: withDefault(list(say), []),
});
export type Grown = Read<typeof grown>;

export const heard = record({ text });
export const accepted = record({ id: text });

const tryClaim = record({ text, kind, from: maybe(origin), who: maybe(text), quotes: withDefault(list(text), []) });
const tryEntry = record({
  title: text,
  summary: text,
  fields: withDefault(list(record({ name: text, text })), []),
  body: withDefault(text, ''),
  quotes: withDefault(list(text), []),
  claims: withDefault(list(tryClaim), []),
});
export type ExtractTryEntry = Read<typeof tryEntry>;

/** 试跑的结果，什么都不存 */
export const tried = record({
  state: oneOf('running', 'done', 'failed'),
  entries: withDefault(list(tryEntry), []),
  dropped: withDefault(list(dropped), []),
  /** 没有可拆的：一句为什么 */
  none: maybe(text),
  why: maybe(text),
});
export type ExtractTried = Read<typeof tried>;

/** 试跑发什么：拿这条收藏、这份说明；改的是哪个方向（「要你填的」照它填）、沉不沉淀（改了还没存时带上） */
export interface ExtractTrial {
  key: string;
  body: string;
  direction?: string;
  settles?: boolean;
}
