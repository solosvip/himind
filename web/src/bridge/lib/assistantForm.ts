// 助手摆出来给用户点的一屏（助手第 18 张）：几块，每块几样，点好了一回交出去。照后台的 app/Sources/Shared/AssistantFormAPI.swift 写。
// 现在只有「一起整理」用（知识库第 42 张）：看中它什么、哪几条收藏一起写、更在意哪几样、写进哪一页。AI 只挑用哪一种、填里面的字，样子归窗口。
import { every, known, parseRef, words, type AssistantRef } from './assistantRead';
import { isFields, isInteger } from './protocol';

/** 和正在整理的那条什么关系：多讲了几样、说的相反、差不多、关系不大 */
const RELATIONS = ['adds', 'against', 'same', 'aside'] as const;
export type FormRelation = (typeof RELATIONS)[number];

/** 一样能点的。suggested 是助手觉得该选的：只写「推荐」，不替用户勾上 */
export interface FormChoice {
  id: string;
  text: string;
  note: string | null;
  suggested: boolean;
}

/** 一条能一起写进来的收藏：on 是一摆出来就勾着 */
export interface FormItem {
  id: string;
  ref: AssistantRef;
  relation: FormRelation;
  note: string;
  on: boolean;
}

/** 能写进的一页：note 写是新的一页，还是已经有的、有几条 */
export interface FormPage {
  id: string;
  title: string;
  note: string;
}

export type FormBlock =
  | { kind: 'choices'; id: string; title: string; choices: FormChoice[] }
  | { kind: 'items'; id: string; title: string; items: FormItem[] }
  /** 一张对比的表：头一格写比的是谁，点表头是「更在意这一样」 */
  | { kind: 'table'; id: string; title: string; head: string; columns: FormChoice[]; rows: { name: string; cells: string[] }[] }
  | { kind: 'page'; id: string; title: string; pages: FormPage[] };

/** 一屏；交出去了、不要了的，那一句里就没有它了 */
export interface AssistantForm {
  id: number;
  /** 交出去那颗按钮写什么 */
  send: string;
  blocks: FormBlock[];
}

/** 一块一块各点了哪几样：写进哪一页的只有一样 */
export type FormPicks = Readonly<Record<string, readonly string[]>>;

/** 交出去的那一句里，选了什么：写在用户说的那一格里。advised 是他一样都没点、照推荐写的：和他自己点的分开记 */
export interface FormChosen {
  title: string;
  texts: string[];
  advised?: true;
}

const parseChoice = (raw: unknown): FormChoice | null =>
  isFields(raw) && typeof raw.id === 'string' && typeof raw.text === 'string'
    ? { id: raw.id, text: raw.text, note: words(raw.note), suggested: raw.suggested === true }
    : null;

function parseItem(raw: unknown): FormItem | null {
  if (!isFields(raw) || typeof raw.id !== 'string') return null;
  const ref = parseRef(raw.ref), relation = known(RELATIONS, raw.relation);
  return ref && relation && { id: raw.id, ref, relation, note: words(raw.note) ?? '', on: raw.on === true };
}

const parsePage = (raw: unknown): FormPage | null =>
  isFields(raw) && typeof raw.id === 'string' && typeof raw.title === 'string' ? { id: raw.id, title: raw.title, note: words(raw.note) ?? '' } : null;

const text = (raw: unknown) => (typeof raw === 'string' ? raw : null);
const parseRow = (raw: unknown) => {
  const cells = isFields(raw) ? every(raw.cells, text) : null;
  return isFields(raw) && typeof raw.name === 'string' && cells ? { name: raw.name, cells } : null;
};

function parseBlock(raw: unknown): FormBlock | null {
  if (!isFields(raw) || typeof raw.id !== 'string' || typeof raw.title !== 'string') return null;
  const { id, title } = raw;
  if (raw.kind === 'choices') {
    const choices = every(raw.choices, parseChoice);
    return choices?.length ? { kind: 'choices', id, title, choices } : null;
  }
  if (raw.kind === 'items') {
    const items = every(raw.items, parseItem);
    return items?.length ? { kind: 'items', id, title, items } : null;
  }
  if (raw.kind === 'page') {
    const pages = every(raw.pages, parsePage);
    return pages?.length ? { kind: 'page', id, title, pages } : null;
  }
  const columns = every(raw.columns, parseChoice), rows = every(raw.rows, parseRow);
  const whole = raw.kind === 'table' && columns?.length && rows?.length && rows.every((one) => one.cells.length === columns.length);
  return whole ? { kind: 'table', id, title, head: words(raw.head) ?? '', columns, rows } : null;
}

/** 有一块读不懂的只丢那一块，别的照画；一块都不剩的当没有 */
export function parseForm(raw: unknown): AssistantForm | null {
  if (!isFields(raw) || !isInteger(raw.id) || !Array.isArray(raw.blocks)) return null;
  const blocks = raw.blocks.flatMap((one) => parseBlock(one) ?? []);
  return blocks.length ? { id: raw.id, send: words(raw.send) ?? '发送', blocks } : null;
}

export const parseChosen = (raw: unknown): FormChosen | null => {
  const texts = isFields(raw) ? every(raw.texts, text) : null;
  return isFields(raw) && typeof raw.title === 'string' && texts?.length ? { title: raw.title, texts, ...(raw.advised === true && { advised: true }) } : null;
};
