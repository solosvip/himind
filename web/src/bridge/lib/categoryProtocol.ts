// 分类（第 1 段第 13 张工单）：后台的 app/Sources/Shared/CategoryAPI.swift。样例在 app/Tests/Samples/WindowMessages.json。
// 各来源共用一套、一个顺序；一条可以在几个分类里（列表里每条的 categories）。按分类看列表、时间轴是 PageQuery 的 category，
// 各来源每个分类几条在 tallies 里（markProtocol.ts）。
import { isCount, isFields, isInteger } from './protocol';

export const CATEGORIES_PATH = '/v1/categories';
export const RENAME_PATH = '/v1/categories/rename';
export const ICON_PATH = '/v1/categories/icon';
export const NOTE_PATH = '/v1/categories/note';
export const REMOVE_PATH = '/v1/categories/delete';
export const ORDER_PATH = '/v1/categories/order';
export const MOVE_PATH = '/v1/categories/move';
export const FILE_PATH = '/v1/items/file';
/** 名字最多几个字（CategoryAPI.maxName） */
export const MAX_NAME = 40;
/** 说明最多几个字（CategoryAPI.maxNote） */
export const MAX_NOTE = 300;

export interface Category {
  id: number;
  name: string;
  /** 名字每个字（词）拼音的头一个字母，小写：搜索面板、⌘K 里打首字母能找到（第 19 张工单，后台算，和作者的一个算法） */
  initials: string;
  /** 用户自己挑的图标（工具/分类图标名单.tsv 里的名字）；null 是照名字自动配 */
  icon: string | null;
  /** 它在哪个分类下面（最多这一层）；最上层的是 null。子分类在名单里紧跟在上一层后面 */
  parent: number | null;
  /** 收什么、不收什么，自动归类时给 AI 看的（快速决策和技能第 05 张）；没写过没有这一项 */
  note?: string;
}

/** 一个来源里一个分类有几条；上一层的连子分类里的一起算 */
export interface CategoryTally {
  category: number;
  source: string;
  count: number;
}

export function parseCategory(body: unknown): Category | null {
  if (!isFields(body) || !isInteger(body.id) || typeof body.name !== 'string' || typeof body.initials !== 'string') return null;
  if (body.icon !== undefined && body.icon !== null && typeof body.icon !== 'string') return null;
  const parent = body.parent ?? null;
  if (parent !== null && !isInteger(parent)) return null;
  const note = body.note ?? null;
  if (note !== null && typeof note !== 'string') return null;
  return { id: body.id, name: body.name, initials: body.initials, icon: body.icon ?? null, parent, ...(note ? { note } : {}) };
}

/** 全部分类，照侧栏的顺序；有一个读不懂就整个算读不懂 */
export function parseCategories(body: unknown): Category[] | null {
  if (!isFields(body) || !Array.isArray(body.categories)) return null;
  const all: Category[] = [];
  for (const raw of body.categories) {
    const one = parseCategory(raw);
    if (!one) return null;
    all.push(one);
  }
  return all;
}

/** 删掉一个分类时，原来在里面的那几条（一起删的子分类里的也算） */
export function parseRemoved(body: unknown): number[] | null {
  if (!isFields(body) || !Array.isArray(body.items) || !body.items.every(isInteger)) return null;
  return body.items;
}

/** tallies 里各来源每个分类几条；旧后台不给，当一个都没有 */
export function parseCategoryTallies(value: unknown): CategoryTally[] | null {
  if (value === undefined) return [];
  if (!Array.isArray(value)) return null;
  const all: CategoryTally[] = [];
  for (const raw of value) {
    if (!isFields(raw) || !isInteger(raw.category) || typeof raw.source !== 'string' || !isCount(raw.count)) return null;
    all.push({ category: raw.category, source: raw.source, count: raw.count });
  }
  return all;
}
