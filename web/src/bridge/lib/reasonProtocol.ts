// 为什么收（快速决策和技能第 14 张，照后台 app/Sources/Shared/ReasonAPI.swift）：一张原因表，加、改名、删、排顺序，
// 给一条记上、去掉一个，让不让 AI 填。哪一条记着哪几个跟着每一条来（Item.reasons），不在这里。
import { parseMarked } from './markProtocol';
import { isFields, isInteger } from './protocol';
import type { Result } from './shell';
import { undoable, type Undoable } from './trashProtocol';

export const REASONS_PATH = '/v1/reasons';
export const RENAME_REASON_PATH = '/v1/reasons/rename';
export const REMOVE_REASON_PATH = '/v1/reasons/remove';
export const ORDER_REASONS_PATH = '/v1/reasons/order';
export const MARK_REASON_PATH = '/v1/reasons/mark';
export const FILLING_PATH = '/v1/reasons/filling';

/** 一个原因的名字最多几个字（和后台 ReasonAPI.maxName 一样） */
export const MAX_REASON = 12;

export interface Reason {
  id: number;
  name: string;
  /** 几条收藏记着它（废纸篓里的不算） */
  items: number;
}

export interface Reasons {
  reasons: Reason[];
  /** AI 在填：选了「快速决策」、开着、同意过 */
  filling: boolean;
  /** 打开之前还要同意发给它，是「快速决策」选的那个的编号；不用问的是 null */
  toAgree: string | null;
}

export interface ReasonApi {
  read(): Promise<Result<Reasons>>;
  create(name: string): Promise<Result<Undoable<Reason>>>;
  rename(id: number, name: string): Promise<Result<Reason>>;
  /** 回原来记着它的那几条 */
  remove(id: number): Promise<Result<Undoable<number[]>>>;
  order(ids: number[]): Promise<Result<Reasons>>;
  /** 给一条记上（add）、去掉一个 */
  mark(id: number, reason: number, add: boolean): Promise<Result<Undoable<number[]>>>;
  fill(on: boolean, agree?: boolean): Promise<Result<Reasons>>;
}

export function parseReason(raw: unknown): Reason | null {
  if (!isFields(raw) || !isInteger(raw.id) || typeof raw.name !== 'string' || !isInteger(raw.items)) return null;
  return { id: raw.id, name: raw.name, items: raw.items };
}

export function parseReasons(body: unknown): Reasons | null {
  if (!isFields(body) || !Array.isArray(body.reasons) || typeof body.filling !== 'boolean') return null;
  const reasons = body.reasons.map(parseReason);
  const toAgree = body.to_agree === undefined ? null : body.to_agree;
  if (reasons.includes(null) || (toAgree !== null && typeof toAgree !== 'string')) return null;
  return { reasons: reasons as Reason[], filling: body.filling, toAgree };
}

export function reasonApi({ get, send }: {
  get<T>(path: string, params: (string | null)[], parse: (body: unknown) => T | null, what: string): Promise<Result<T>>;
  send<T>(method: 'PUT' | 'POST', path: string, body: unknown, parse: (body: unknown) => T | null, what: string): Promise<Result<T>>;
}): ReasonApi {
  return {
    read: () => get(REASONS_PATH, [], parseReasons, '收藏原因'),
    create: (name) => send('POST', REASONS_PATH, { name }, undoable(parseReason), '收藏原因'),
    rename: (id, name) => send('POST', RENAME_REASON_PATH, { id, name }, parseReason, '收藏原因'),
    remove: (id) => send('POST', REMOVE_REASON_PATH, { id }, undoable(parseMarked), '收藏原因'),
    order: (ids) => send('POST', ORDER_REASONS_PATH, { ids }, parseReasons, '收藏原因'),
    mark: (id, reason, add) => send('POST', MARK_REASON_PATH, { id, reason, add }, undoable(parseMarked), '收藏原因'),
    fill: (on, agree) => send('POST', FILLING_PATH, { on, agree }, parseReasons, '收藏原因'),
  };
}
