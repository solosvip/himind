// AI 自动放分类没问通的（快速决策和技能第 12 张，照后台 app/Sources/Shared/FilingAPI.swift）：一直没问通、不再自己试的是哪几条、最近一条为什么，
// 点了重试都从头来；「可能是」的那个不是。哪个分类是 AI 放的、可能是哪几个跟着每一条来（Item.aiCategories、maybeCategories），不在这里。
import { isFields, isInteger, parseItems, type Item } from './protocol';
import type { Result } from './shell';
import { parseMarked } from './markProtocol';
import { findApi, type FindApi } from './findProtocol';
import { reasonApi, type ReasonApi } from './reasonProtocol';
import { undoable, type Undoable } from './trashProtocol';

export const STUCK_PATH = '/v1/filing/stuck';
export const RETRY_FILING_PATH = '/v1/filing/retry';
export const REFUSE_PATH = '/v1/filing/refuse';

export interface StuckFilings {
  items: Item[];
  /** 一条都没有时是空的 */
  problem: string;
  /** 整队停着（额度用完、余额不足、密钥不对……）：为什么、几点自己再试（正在试的是 null）、还剩几条；没停是 null */
  stopped: { why: string; until: Date | null; left: number } | null;
}

export interface FilingApi {
  stuck(): Promise<Result<StuckFilings>>;
  /** 回从头再试的是哪几条 */
  retry(): Promise<Result<number[]>>;
  /** 「可能是」的那个不是：以后不再提；回变了的那几条，能撤销（第 13 张） */
  refuse(id: number, category: number): Promise<Result<Undoable<number[]>>>;
  /** 为什么收（第 14 张），和分类一回问完 */
  reasons: ReasonApi;
  /** 新建分类、改了说明以后在尚未归类里找一遍（第 15 张） */
  finds: FindApi;
}

export function parseStuck(body: unknown): StuckFilings | null {
  if (!isFields(body)) return null;
  const items = parseItems({ items: body.items });
  const problem = body.problem === undefined ? '' : body.problem;
  const stopped = parseStopped(body);
  return items && typeof problem === 'string' && stopped !== undefined ? { items, problem, stopped } : null;
}

function parseStopped({ stopped, until, waiting }: Record<string, unknown>): StuckFilings['stopped'] | undefined {
  if (stopped === undefined || stopped === null) return null;
  const at = typeof until === 'string' ? new Date(until) : null;
  if (typeof stopped !== 'string' || !isInteger(waiting) || (at && Number.isNaN(at.getTime()))) return undefined;
  return { why: stopped, until: at, left: waiting as number };
}

export function parseFilingsRetried(body: unknown): number[] | null {
  return isFields(body) && Array.isArray(body.retried) && body.retried.every(isInteger) ? (body.retried as number[]) : null;
}

export function filingApi({ get, send }: {
  get<T>(path: string, params: (string | null)[], parse: (body: unknown) => T | null, what: string): Promise<Result<T>>;
  send<T>(method: 'PUT' | 'POST', path: string, body: unknown, parse: (body: unknown) => T | null, what: string): Promise<Result<T>>;
}): FilingApi {
  return {
    stuck: () => get(STUCK_PATH, [], parseStuck, '自动分类失败的'),
    retry: () => send('POST', RETRY_FILING_PATH, {}, parseFilingsRetried, '重试的结果'),
    refuse: (id, category) => send('POST', REFUSE_PATH, { id, category }, undoable(parseMarked), '这条收藏'),
    reasons: reasonApi({ get, send }),
    finds: findApi({ get, send }),
  };
}
