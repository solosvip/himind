// 助手替他点的几样（助手第 12～14 张，docs/adr/0031）：做什么、到哪一步了、带窗口去哪。照后台的 app/Sources/Shared/AssistantAPI.swift 写。
import { known, parseRef, words, type AssistantRef } from './assistantRead';
import type { Filter } from './markProtocol';
import { PROMPT_KINDS, type PromptKind } from './promptsProtocol';
import { isFields, isInteger } from './protocol';

/** waiting 备好了，等他点「执行」；declined 他点了「取消」；undone 撤销了 */
const STATES = ['waiting', 'doing', 'done', 'failed', 'declined', 'undone'] as const;
const HOWS = ['here', 'browser', 'finder'] as const;
export type DeedChoice = 'run' | 'cancel' | 'stop' | 'undo';

/** 去窗口的哪儿：一页，或者一样东西 */
export interface AssistantGoing {
  /** 写法和 nav 的 Page 一样 */
  page?: { source: string; path: string[] };
  /** 来源那一页只看哪一类 */
  filter?: Filter;
  /** 提示词那一页看哪一类 */
  kind?: PromptKind | 'bin';
  ref?: AssistantRef;
  /** 在窗口里打开；收藏还能在浏览器里打开原网页、在访达里显示 */
  how: (typeof HOWS)[number];
}

export interface AssistantDeed {
  id: number;
  title: string;
  /** 为什么要他点 */
  detail: string | null;
  state: (typeof STATES)[number];
  problem: string | null;
  /** 撤得回去 */
  undoable: boolean;
  going?: AssistantGoing;
}

export function parseDeed(raw: unknown): AssistantDeed | null {
  if (!isFields(raw) || !isInteger(raw.id) || typeof raw.title !== 'string') return null;
  const state = known(STATES, raw.state), going = parseGoing(raw.going);
  return state && {
    id: raw.id, title: raw.title, detail: words(raw.detail), state, problem: words(raw.problem), undoable: raw.undoable === true, ...(going && { going }),
  };
}

/** 读不懂要去哪的，那一行照写，只是去不了 */
export function parseGoing(raw: unknown): AssistantGoing | null {
  if (!isFields(raw)) return null;
  const how = known(HOWS, raw.how), ref = parseRef(raw.ref);
  const filter = known(['unread', 'starred'] as const, raw.filter), kind = known([...PROMPT_KINDS, 'bin'] as const, raw.kind);
  const [source, ...path] = Array.isArray(raw.page) && raw.page.every((one) => typeof one === 'string') ? (raw.page as string[]) : [];
  if (!how || !(ref || source)) return null;
  return { how, ...(source && { page: { source, path } }), ...(filter && { filter }), ...(kind && { kind }), ...(ref && { ref }) };
}
