// 阅读状态和标星（第 1 段第 12 张工单）：后台的 app/Sources/Shared/MarkAPI.swift。样例在 app/Tests/Samples/WindowMessages.json。
// 列表和时间轴能只要未读、标星的（Filter）；标几条回真的变了的那几条，带撤销编号（第 15 张工单）；各来源各几条给侧栏的未读数、筛选旁的条数，
// 都不算废纸篓里的，废纸篓里几条另写（trashed）。
import { parseCategoryTallies, type CategoryTally } from './categoryProtocol';
import { isCount, isFields, isInteger } from './protocol';

export const MARK_PATH = '/v1/items/mark';
export const TALLIES_PATH = '/v1/items/tallies';

/** 列表、时间轴只要哪一类（WindowAPI.Filter）；不写是全部 */
export type Filter = 'unread' | 'starred';

/** 要改的：读过（false 是标为未读）、标星（false 是取消）、不给其他 AI 看（false 是给看）；不写的不改 */
export interface Mark {
  read?: boolean;
  starred?: boolean;
  withheld?: boolean;
}

/** 一个来源各几条 */
export interface Tally {
  source: string;
  total: number;
  unread: number;
  starred: number;
  /** 废纸篓里几条（第 15 张工单；别的数字都不算它们） */
  trashed: number;
  /** 尚未归类：一个分类都没进的几条（待定第 31 张；废纸篓里的不算） */
  unsorted: number;
  /** 归档的几条（GitHub这条线第 14 张；别的数字都不算它们） */
  archived: number;
}

/** 各来源各几条，和各来源每个分类几条（第 13 张工单） */
export interface Tallies {
  sources: Tally[];
  categories: CategoryTally[];
}

/** 后台回的「真的变了的那几条」 */
export function parseMarked(body: unknown): number[] | null {
  if (!isFields(body) || !Array.isArray(body.changed) || !body.changed.every(isInteger)) return null;
  return body.changed;
}

/** 后台回的各来源各几条；有一个来源、一个分类读不懂就整个算读不懂 */
export function parseTallies(body: unknown): Tallies | null {
  if (!isFields(body) || !Array.isArray(body.sources)) return null;
  const sources: Tally[] = [];
  for (const raw of body.sources) {
    if (!isFields(raw) || typeof raw.source !== 'string' || !isCount(raw.total) || !isCount(raw.unread) || !isCount(raw.starred)) return null;
    // 旧后台没给废纸篓里几条：算没有
    const trashed = raw.trashed === undefined ? 0 : raw.trashed;
    // 旧后台没给尚未归类几条：算没有
    const unsorted = raw.unsorted === undefined ? 0 : raw.unsorted;
    const archived = raw.archived === undefined ? 0 : raw.archived;
    if (!isCount(trashed) || !isCount(unsorted) || !isCount(archived)) return null;
    sources.push({ source: raw.source, total: raw.total, unread: raw.unread, starred: raw.starred, trashed, unsorted, archived });
  }
  const categories = parseCategoryTallies(body.categories);
  return categories ? { sources, categories } : null;
}
