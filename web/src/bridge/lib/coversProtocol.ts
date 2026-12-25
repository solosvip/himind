// 给一个 GitHub 项目换封面、重做封面用的路和回话的格式（GitHub这条线第 09 张），照后台的 app/Sources/Shared/ProjectCoverAPI.swift 写；
// 样例在 app/Tests/Samples/WindowMessages.json。能换的有哪几张、重做到哪了跟着「存下了什么」（articleProtocol 的 project）来，
// 这里管换、照项目重新画一张（要花钱，点一次画一张）、哪几个在画、画图时说的话。
import type { ImportWire } from './importProtocol';
import { isCount, isFields, parseTime } from './protocol';
import type { Result } from './shell';

export const COVERS_USE_PATH = '/v1/github/covers/use';
export const COVERS_ADD_PATH = '/v1/github/covers/add';
export const COVERS_DRAW_PATH = '/v1/github/covers/draw';
export const COVERS_BATCH_PATH = '/v1/github/covers/batch';
export const COVERS_CANCEL_PATH = '/v1/github/covers/cancel';
export const COVERS_DISMISS_PATH = '/v1/github/covers/dismiss';
export const COVERS_REDRAWS_PATH = '/v1/github/covers/redraws';
export const COVERS_PROMPT_PATH = '/v1/github/covers/prompt';
export const COVERS_PATHS = [
  COVERS_USE_PATH, COVERS_ADD_PATH, COVERS_DRAW_PATH, COVERS_BATCH_PATH, COVERS_CANCEL_PATH, COVERS_DISMISS_PATH,
  COVERS_REDRAWS_PATH, COVERS_PROMPT_PATH,
];

/** original 项目原来的（都没有就是星图）；moved 从 HiGitHub 搬来的；own 用户自己选的；drawn 重做的 */
export const COVER_KINDS = ['original', 'moved', 'own', 'drawn'] as const;

export interface ProjectCoverChoice {
  /** 换的时候写它 */
  name: string;
  kind: (typeof COVER_KINDS)[number];
  /** 什么时候放进来的；原来的、搬来的是 null */
  at: Date | null;
  current: boolean;
  /** 小图的地址。原来的正用着时是 null（列表那一行里就有），没有图、画星图的也是 null */
  src: string | null;
}

/** unset 没给「重做封面」选模型；waiting 排在别的后面，还没发出去；failed 没画成，problem 写着为什么 */
export const REDRAW_PHASES = ['unset', 'idle', 'waiting', 'drawing', 'failed'] as const;

/** 一个项目的封面重做到哪了 */
export interface Redraw {
  phase: (typeof REDRAW_PHASES)[number];
  /** 什么时候发出去的；drawing 才有 */
  since: Date | null;
  problem: string | null;
  /** 再画一张大约多少钱（元）；没填的是 null */
  price: number | null;
  /** 没等到、但接口那边可能已经画好了：再点是接着取这一张，不重新下单 */
  kept: boolean;
}

export interface RedrawEntry {
  id: number;
  /** 作者/名字 */
  name: string;
  problem: string | null;
  /** 还排着、没发出去：取消不花钱 */
  waiting: boolean;
}

/** 几个项目一起重做，要花多少 */
export interface CoverQuote {
  /** 要新下单的几张 */
  count: number;
  /** 下过单、没等到的几张：接着取，不再花钱 */
  kept: number;
  /** 已经排着、正在画的几张：不重复画 */
  going: number;
  /** 一张大约多少钱（元）；没填的是 null */
  price: number | null;
  /** 最多同时画几张 */
  parallel: number;
}

/** 哪几个正在画（连排着的）、哪几个没画成 */
export interface Redraws {
  drawing: RedrawEntry[];
  failed: RedrawEntry[];
}

/** 画图时说的话；standard 是没改过、自带的那一份 */
export interface CoverPrompt {
  text: string;
  standard: boolean;
}

export interface ProjectCoversApi {
  /** 换成哪一张；回换完以后的几张 */
  use(id: number, name: string): Promise<Result<ProjectCoverChoice[]>>;
  /** 弹出系统的面板选一张图；点了取消是 null */
  pick(): Promise<Result<string | null>>;
  /** 用这张图：留一份，换上 */
  add(id: number, path: string): Promise<Result<ProjectCoverChoice[]>>;
  /** 照这个项目重新画一张，花一张的钱；已经排着、正在画的不再下单 */
  draw(id: number): Promise<Result<Redraw>>;
  /** 几个项目一起；order 是 false 只看一眼要花多少，什么都不动 */
  drawMany(ids: readonly number[], order: boolean): Promise<Result<CoverQuote>>;
  /** 还没发出去的都不画了 */
  cancel(): Promise<Result<Redraws>>;
  /** 没画成的那句收起来 */
  dismiss(id: number): Promise<Result<Redraw>>;
  redraws(): Promise<Result<Redraws>>;
  prompt(): Promise<Result<CoverPrompt>>;
  /** null 是恢复默认 */
  setPrompt(text: string | null): Promise<Result<CoverPrompt>>;
}

export function coversApi({ get, send, pick }: ImportWire): ProjectCoversApi {
  const parse = (body: unknown) => (isFields(body) ? parseCovers(body.covers) : null);
  return {
    use: (id, name) => send('POST', COVERS_USE_PATH, { id, name }, parse, '封面'),
    pick,
    add: (id, path) => send('POST', COVERS_ADD_PATH, { id, path }, parse, '封面'),
    draw: (id) => send('POST', COVERS_DRAW_PATH, { id }, parseRedraw, '封面'),
    drawMany: (ids, order) => send('POST', COVERS_BATCH_PATH, { ids, order }, parseQuote, '封面'),
    cancel: () => send('POST', COVERS_CANCEL_PATH, {}, parseRedraws, '封面'),
    dismiss: (id) => send('POST', COVERS_DISMISS_PATH, { id }, parseRedraw, '封面'),
    redraws: () => get(COVERS_REDRAWS_PATH, [], parseRedraws, '封面'),
    prompt: () => get(COVERS_PROMPT_PATH, [], parsePrompt, '提示词'),
    setPrompt: (text) => send('POST', COVERS_PROMPT_PATH, text === null ? {} : { text }, parsePrompt, '提示词'),
  };
}

/** 有一张读不懂整份不认：少一张、认错哪张在用，换起来都是错的 */
export function parseCovers(raw: unknown): ProjectCoverChoice[] | null {
  if (!Array.isArray(raw)) return null;
  const covers = raw.map((one): ProjectCoverChoice | null => {
    if (!isFields(one) || typeof one.name !== 'string' || !one.name || typeof one.current !== 'boolean') return null;
    const kind = COVER_KINDS.find((known) => known === one.kind);
    const at = one.at === undefined ? null : parseTime(one.at);
    const src = one.src === undefined ? null : one.src;
    if (!kind || (one.at !== undefined && !at) || (src !== null && (typeof src !== 'string' || !src))) return null;
    return { name: one.name, kind, at: at ?? null, current: one.current, src };
  });
  return covers.every((one) => one !== null) ? (covers as ProjectCoverChoice[]) : null;
}

const words = (value: unknown) => (typeof value === 'string' && value ? value : null);

export function parseRedraw(raw: unknown): Redraw | null {
  if (!isFields(raw)) return null;
  const phase = REDRAW_PHASES.find((known) => known === raw.phase);
  if (!phase) return null;
  const price = typeof raw.price === 'number' && raw.price >= 0 ? raw.price : null;
  return { phase, since: raw.since === undefined ? null : (parseTime(raw.since) ?? null), problem: words(raw.problem), price, kept: raw.kept === true };
}

export function parseRedraws(raw: unknown): Redraws | null {
  if (!isFields(raw)) return null;
  const list = (value: unknown): RedrawEntry[] | null => {
    if (!Array.isArray(value)) return null;
    const entries = value.map((one): RedrawEntry | null => {
      const name = isFields(one) ? words(one.name) : null;
      return isFields(one) && isCount(one.id) && name ? { id: one.id, name, problem: words(one.problem), waiting: one.waiting === true } : null;
    });
    return entries.every((one) => one !== null) ? (entries as RedrawEntry[]) : null;
  };
  const [drawing, failed] = [list(raw.drawing), list(raw.failed)];
  return drawing && failed ? { drawing, failed } : null;
}

export function parseQuote(raw: unknown): CoverQuote | null {
  if (!isFields(raw)) return null;
  const { count, kept, going, price, parallel } = raw;
  if (!isCount(count) || !isCount(kept) || !isCount(going) || !isCount(parallel) || parallel < 1) return null;
  return { count, kept, going, parallel, price: typeof price === 'number' && price >= 0 ? price : null };
}

export function parsePrompt(raw: unknown): CoverPrompt | null {
  return isFields(raw) && words(raw.text) && typeof raw.standard === 'boolean' ? { text: words(raw.text)!, standard: raw.standard } : null;
}
