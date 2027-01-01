// 助手摆出来给用户点的一屏（助手第 18 张）：几块，点好了一回交出去。照后台的 app/Sources/Shared/AssistantFormAPI.swift 写。
// 现在只有「一起整理」用（知识库第 42 张）。助手先替他想完：为什么收、分类对不对，改好了摆着；只问一件，以后做什么事用得上它；
// 照答的那件摆出收藏里能补上的、还没人讲到的、写成哪几页。AI 只挑用哪一种、填里面的字，样子归窗口。
import { every, known, parseRef, words, type AssistantRef } from './assistantRead';
import { isFields, isInteger } from './protocol';

/** 和正在整理的那条什么关系：多讲了几样、说的相反、差不多、关系不大 */
const RELATIONS = ['adds', 'against', 'same', 'aside'] as const;
export type FormRelation = (typeof RELATIONS)[number];

/** 一颗胶囊：为什么收的一个原因、一个分类。on 是助手觉得该有的 */
export interface FormLabel {
  id: string;
  text: string;
  on: boolean;
}

/** 一件能点的。makes 是写成哪一种内容（做法、对比……）；suggested 是助手觉得该选的：只写「推荐」，不替用户勾上；
 *  alone 是选了它别的就不选（「不用写」），值是这时候交出去那颗按钮写什么 */
export interface FormChoice {
  id: string;
  text: string;
  makes: string | null;
  note: string | null;
  suggested: boolean;
  alone: string | null;
}

/** when：选了里面哪一样才摆出来（choices 里的 id），空的一直在 */
interface Waits {
  when: readonly string[];
}

/** 一条能一起写进来的收藏：on 是一摆出来就勾着 */
export interface FormItem extends Waits {
  id: string;
  ref: AssistantRef;
  relation: FormRelation;
  note: string;
  on: boolean;
}

/** 会写成的一页：note 写是哪一种内容、新的还是已经有的、放在树上哪儿 */
export interface FormPage extends Waits {
  id: string;
  title: string;
  note: string;
}

export type FormBlock =
  /** 标着的几颗，点一下去掉、再点加上；others 收在「＋」里；note 写助手怎么想的、改了哪颗 */
  | { kind: 'labels'; id: string; title: string; note: string | null; labels: FormLabel[]; others: FormLabel[] }
  | { kind: 'choices'; id: string; title: string; choices: FormChoice[] }
  | { kind: 'items'; id: string; title: string; items: FormItem[] }
  /** 这几条都没讲到的：写进那一页的「待补充」 */
  | { kind: 'gaps'; id: string; title: string; gaps: (Waits & { text: string })[] }
  | { kind: 'pages'; id: string; title: string; pages: FormPage[] };

/** 一屏；交出去了、不要了的，那一句里就没有它了 */
export interface AssistantForm {
  id: number;
  /** 交出去那颗按钮写什么：点过的、一样都没点的（照推荐的来） */
  send: string;
  rest: string;
  blocks: FormBlock[];
}

/** 一块一块各点了哪几样 */
export type FormPicks = Readonly<Record<string, readonly string[]>>;

/** 交出去的那一句里，选了什么：写在用户说的那一格里。advised 是他一样都没点、照推荐写的：和他自己点的分开记 */
export interface FormChosen {
  title: string;
  texts: string[];
  advised?: true;
}

/** 几样怎么分行：都是两三个字的（照着做、长知识）排在一行，不然一行一个 */
export const linesOf = (texts: readonly string[]): readonly string[] => (texts.every((one) => one.length <= 8) && texts.length ? [texts.join('、')] : texts);

const text = (raw: unknown) => (typeof raw === 'string' ? raw : null);
const waits = (raw: unknown) => every(raw, text) ?? [];

const parseLabel = (raw: unknown): FormLabel | null =>
  isFields(raw) && typeof raw.id === 'string' && typeof raw.text === 'string' ? { id: raw.id, text: raw.text, on: raw.on === true } : null;

const parseChoice = (raw: unknown): FormChoice | null =>
  isFields(raw) && typeof raw.id === 'string' && typeof raw.text === 'string'
    ? { id: raw.id, text: raw.text, makes: words(raw.makes), note: words(raw.note), suggested: raw.suggested === true, alone: words(raw.alone) }
    : null;

function parseItem(raw: unknown): FormItem | null {
  if (!isFields(raw) || typeof raw.id !== 'string') return null;
  const ref = parseRef(raw.ref), relation = known(RELATIONS, raw.relation);
  return ref && relation && { id: raw.id, ref, relation, note: words(raw.note) ?? '', on: raw.on === true, when: waits(raw.when) };
}

const parsePage = (raw: unknown): FormPage | null =>
  isFields(raw) && typeof raw.id === 'string' && typeof raw.title === 'string'
    ? { id: raw.id, title: raw.title, note: words(raw.note) ?? '', when: waits(raw.when) }
    : null;

const parseGap = (raw: unknown) => (isFields(raw) && typeof raw.text === 'string' ? { text: raw.text, when: waits(raw.when) } : null);

function parseBlock(raw: unknown): FormBlock | null {
  if (!isFields(raw) || typeof raw.id !== 'string' || typeof raw.title !== 'string') return null;
  const { id, title, kind } = raw;
  if (kind === 'labels') {
    const labels = every(raw.labels, parseLabel);
    return labels?.length ? { kind, id, title, note: words(raw.note), labels, others: every(raw.others, parseLabel) ?? [] } : null;
  }
  if (kind === 'choices') {
    const choices = every(raw.choices, parseChoice);
    return choices?.length ? { kind, id, title, choices } : null;
  }
  if (kind === 'items') {
    const items = every(raw.items, parseItem);
    return items?.length ? { kind, id, title, items } : null;
  }
  if (kind === 'gaps') {
    const gaps = every(raw.gaps, parseGap);
    return gaps?.length ? { kind, id, title, gaps } : null;
  }
  const pages = kind === 'pages' ? every(raw.pages, parsePage) : null;
  return pages?.length ? { kind: 'pages', id, title, pages } : null;
}

/** 有一块读不懂的只丢那一块，别的照画；一块都不剩的当没有 */
export function parseForm(raw: unknown): AssistantForm | null {
  if (!isFields(raw) || !isInteger(raw.id) || !Array.isArray(raw.blocks)) return null;
  const blocks = raw.blocks.flatMap((one) => parseBlock(one) ?? []);
  return blocks.length ? { id: raw.id, send: words(raw.send) ?? '发送', rest: words(raw.rest) ?? '按推荐写', blocks } : null;
}

export const parseChosen = (raw: unknown): FormChosen | null => {
  const texts = isFields(raw) ? every(raw.texts, text) : null;
  return isFields(raw) && typeof raw.title === 'string' && texts?.length ? { title: raw.title, texts, ...(raw.advised === true && { advised: true }) } : null;
};
