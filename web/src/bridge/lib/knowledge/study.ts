// 「自动读取」（后台的 /v1/knowledge/study…，样例 app/Tests/Samples/knowledge/study.json）：开没开、读到哪了、花了多少，一次存入太多等着确认的，以前收的还有多少。
// 钱的单位是美元：paid 是接口报的、真要付的；worth 是用订阅里的额度问的，照接口价折合多少。没有的是 null。
// 后台一变只推一声 {"type":"kb","ids":["j-study"]}，听到了再取一回。
import type { Result } from '../shell';
import { count, flag, list, maybe, number, record, text, time, type Read, type Reader } from './reader';

export const STUDY_PATH = '/v1/knowledge/study';
export const STUDY_OLDER_PATH = '/v1/knowledge/study/older';
/** 推来的那一声带的号 */
export const STUDY_SIGN = 'j-study';

const amount: Reader<number> = (raw) => (typeof raw === 'number' && Number.isFinite(raw) && raw >= 0 ? raw : undefined);
const money = record({ paid: maybe(amount), worth: maybe(amount) });
export type StudyMoney = Read<typeof money>;

export const studyState = record({
  on: flag,
  /** 设置里列不列这一组 */
  offered: flag,
  today: count,
  /** 排着的几条，其中点了要补读的几条 */
  waiting: count,
  filling: count,
  /** 一次存入太多、等着确认的几条，不算在排着的里 */
  held: count,
  /** 试过几回都没读成的 */
  failed: count,
  /** 以前收的、还没读过的 */
  older: count,
  month: record({ items: count, money: maybe(money) }),
  /** 读一条大约多少；没读过的写不出来 */
  each: maybe(money),
  /** 订阅这一周的额度用到几成（0～1） */
  week: maybe(record({ used: amount, resets: time })),
  /** 整队停住了，要用户去改：为什么 */
  stopped: maybe(text),
  /** 自己会好的：在等什么、等到几点 */
  paused: maybe(text),
  until: maybe(time),
});
export type StudyState = Read<typeof studyState>;

const picked = record({ sources: list(text), categories: list(number) });
export const studyOlder = record({
  count,
  sources: list(record({ id: text, count })),
  categories: list(record({ id: number, count })),
  /** 上回挑的；没挑过是 null */
  picked: maybe(picked),
});
export type StudyOlder = Read<typeof studyOlder>;
/** 只要这几个来源、这几个分类的；空的是都要 */
export type StudyPick = Read<typeof picked>;

/** on、off 以后存的读不读；start、skip 等着确认的那一批读不读；fill 补读以前的、stop 停下；read 读这几条；retry 没读成的、停住的再来 */
export type StudyAct =
  | { action: 'on' | 'off' | 'start' | 'skip' | 'stop' | 'retry' }
  | ({ action: 'fill' } & StudyPick)
  | { action: 'read'; keys: readonly string[] };

export interface StudyApi {
  state(): Promise<Result<StudyState>>;
  act(act: StudyAct): Promise<Result<StudyState>>;
  /** 照这样挑，以前收的有多少条没读过 */
  older(pick: StudyPick): Promise<Result<StudyOlder>>;
}

export function studyApi(shell: {
  get<T>(path: string, params: (string | null)[], parse: (body: unknown) => T | null, what: string): Promise<Result<T>>;
  send<T>(method: 'POST', path: string, body: unknown, parse: (body: unknown) => T | null, what: string): Promise<Result<T>>;
}): StudyApi {
  const read = (body: unknown) => studyState(body) ?? null;
  const some = (name: string, all: readonly (string | number)[]) => (all.length ? `${name}=${encodeURIComponent(all.join(','))}` : null);
  return {
    state: () => shell.get(STUDY_PATH, [], read, '自动读取'),
    act: (act) => shell.send('POST', STUDY_PATH, act, read, '自动读取'),
    older: ({ sources, categories }) =>
      shell.get(STUDY_OLDER_PATH, [some('sources', sources), some('categories', categories)], (body) => studyOlder(body) ?? null, '以前的收藏'),
  };
}
