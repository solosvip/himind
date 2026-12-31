// 读助手、报告、改动的回话都用的几样：一串里每个都要读得懂、有字的才算、认得的那几种，和指着的一样东西。
import { isFields, isInteger } from './protocol';

/** 一串里每个都读得懂才算；读不懂回 null */
export function every<T>(raw: unknown, read: (one: unknown) => T | null): T[] | null {
  if (!Array.isArray(raw)) return null;
  const all = raw.map(read);
  return all.every((one) => one !== null) ? (all as T[]) : null;
}

export const words = (value: unknown) => (typeof value === 'string' && value ? value : null);
export const known = <T extends string>(names: readonly T[], value: unknown) => names.find((one) => one === value) ?? null;

const KINDS = ['item', 'topic', 'entry', 'prompt', 'report', 'edit', 'web'] as const;
/** 知识库里的一处：哪一页、哪一句 */
export interface EditSpot {
  topic: string;
  claim: string | null;
}

/** 答里指着的一样；后来删了的不在里面 */
export interface AssistantRef {
  key: string;
  /** web 是网上的一页：点了在浏览器里打开，author 是哪个网站 */
  kind: (typeof KINDS)[number];
  title: string;
  /** 收藏、提示词、报告、改过的一批的编号 */
  id: number | null;
  author: string | null;
  source: string | null;
  /** 网页的网址；别的不写 */
  url?: string;
  /** 改过的一批，一共只改了知识库里的一处：不去那一批的页，去这儿 */
  at?: EditSpot;
}

export function parseRef(raw: unknown): AssistantRef | null {
  if (!isFields(raw) || typeof raw.key !== 'string' || typeof raw.title !== 'string') return null;
  const kind = known(KINDS, raw.kind), url = words(raw.url), id = isInteger(raw.id) ? raw.id : null;
  return kind && { key: raw.key, kind, title: raw.title, id, author: words(raw.author), source: words(raw.source), ...(url && { url }) };
}
