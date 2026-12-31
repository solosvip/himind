// 新建分类以后在「尚未归类」里找一遍（快速决策和技能第 15 张，照后台 app/Sources/Shared/FindAPI.swift）：
// 新建了分类、改了分类说明，「尚未归类」顶上一行问要不要找；点了「查找」后台一条条问，能停；找到的列在那一行，点了才放进去
// （放进去走分类那条路 CategoryApi 的 file，能撤销）。
import { isCount, isFields, isInteger, parseItems, type Item } from './protocol';
import type { Result } from './shell';

export const FINDS_PATH = '/v1/finds';
export const START_FIND_PATH = '/v1/finds/start';
export const STOP_FIND_PATH = '/v1/finds/stop';
export const CLOSE_FIND_PATH = '/v1/finds/close';

/** 等用户点「查找」、在找、停下了（用户停的、没问通的）、找完了 */
export type FindState = 'offered' | 'finding' | 'stopped' | 'done';
const STATES: readonly string[] = ['offered', 'finding', 'stopped', 'done'];

export interface Find {
  category: number;
  state: FindState;
  /** 看过几条、一共要看几条；等着点的，total 是现在点了要看几条 */
  asked: number;
  total: number;
  /** 够有把握、现在还尚未归类、没说过不是的，新存的在前 */
  found: Item[];
  /** 没问通停下的原因（后台包装过的一句，不带接口的原话）；用户自己停的是空的 */
  problem: string;
  /** 在找、可是接口暂时不通，正等着自己接着问（快速决策和技能第 18 张）：等到几点、为什么；没在等是 null */
  waiting: FindWaiting | null;
}

/** busy：太频繁或额度满了；server：所选模型的服务出错；offline：网断了、连不上；refused：密钥、余额不行，要用户去改的（problem 写着为什么） */
export interface FindWaiting {
  until: Date;
  why: 'busy' | 'server' | 'offline' | 'refused';
  problem?: string;
}
const WHYS: readonly string[] = ['busy', 'server', 'offline', 'refused'];

function parseWaiting(body: unknown): FindWaiting | null | undefined {
  if (body === undefined || body === null) return null;
  if (!isFields(body) || typeof body.until !== 'string' || typeof body.why !== 'string' || !WHYS.includes(body.why)) return undefined;
  const until = new Date(body.until);
  if (Number.isNaN(until.getTime())) return undefined;
  return { until, why: body.why as FindWaiting['why'], ...(typeof body.problem === 'string' ? { problem: body.problem } : {}) };
}

export interface FindApi {
  /** 还没关掉的那几行，照新建的先后；找完了一条都没找到的后台不写 */
  list(): Promise<Result<Find[]>>;
  /** 开始找；停下的接着找。again：照新说明从头找 */
  start(categories: number[], again?: boolean): Promise<Result<Find[]>>;
  stop(categories: number[]): Promise<Result<Find[]>>;
  /** 那一行点了「关闭」：不再出现，找到的留着「可能是」 */
  close(categories: number[]): Promise<Result<Find[]>>;
}

function parseFind(body: unknown): Find | null {
  if (!isFields(body) || !isInteger(body.category) || typeof body.state !== 'string' || !STATES.includes(body.state)) return null;
  if (!isCount(body.asked) || !isCount(body.total)) return null;
  const found = parseItems({ items: body.found ?? [] });
  const problem = body.problem ?? '';
  const waiting = parseWaiting(body.waiting);
  if (!found || typeof problem !== 'string' || waiting === undefined) return null;
  return { category: body.category, state: body.state as FindState, asked: body.asked, total: body.total, found, problem, waiting };
}

export function parseFinds(body: unknown): Find[] | null {
  if (!isFields(body) || !Array.isArray(body.finds)) return null;
  const finds = body.finds.map(parseFind);
  return finds.every((one): one is Find => one !== null) ? finds : null;
}

export function findApi({ get, send }: {
  get<T>(path: string, params: (string | null)[], parse: (body: unknown) => T | null, what: string): Promise<Result<T>>;
  send<T>(method: 'PUT' | 'POST', path: string, body: unknown, parse: (body: unknown) => T | null, what: string): Promise<Result<T>>;
}): FindApi {
  return {
    list: () => get(FINDS_PATH, [], parseFinds, '查找的进度'),
    start: (categories, again) => send('POST', START_FIND_PATH, again ? { categories, again } : { categories }, parseFinds, '查找的进度'),
    stop: (categories) => send('POST', STOP_FIND_PATH, { categories }, parseFinds, '查找的进度'),
    close: (categories) => send('POST', CLOSE_FIND_PATH, { categories }, parseFinds, '查找的进度'),
  };
}
