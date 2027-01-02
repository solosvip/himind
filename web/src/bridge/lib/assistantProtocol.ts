// 和助手说话用的路和回话的格式（助手第 05 张），照后台的 app/Sources/Shared/AssistantAPI.swift 写；样例在 app/Tests/Samples/WindowMessages.json。
// 说一句记下就回，它在后台接着答；正在答的写到哪了隔一会儿问一次（line）。说完、停下、换了一段，外框推一声「assistant」，整段再要一遍。
import { parseDeed, type AssistantDeed, type DeedChoice } from './assistantDeeds';
import { parseChosen, parseForm, type AssistantForm, type FormChosen, type FormPicks } from './assistantForm';
import { every, known, parseRef, words, type AssistantRef } from './assistantRead';
import { parseEditSummary, type EditSummary } from './editProtocol';
import type { ImportWire } from './importProtocol';
import { isFields, isInteger, parseTime } from './protocol';
import type { Result } from './shell';

export const ASSISTANT_PATH = '/v1/assistant';
export const ASSISTANT_LINE_PATH = '/v1/assistant/line';
export const ASSISTANT_SAY_PATH = '/v1/assistant/say';
export const ASSISTANT_STOP_PATH = '/v1/assistant/stop';
export const ASSISTANT_NEW_PATH = '/v1/assistant/new';
export const ASSISTANT_PAST_PATH = '/v1/assistant/past';
export const ASSISTANT_REOPEN_PATH = '/v1/assistant/reopen';
export const ASSISTANT_UNDO_PATH = '/v1/assistant/undo';
export const ASSISTANT_DEED_PATH = '/v1/assistant/deed';
export const ASSISTANT_KEEP_PATH = '/v1/assistant/keep';
export const ASSISTANT_FORM_PATH = '/v1/assistant/form';
export const ASSISTANT_PATHS = [
  ASSISTANT_PATH, ASSISTANT_LINE_PATH, ASSISTANT_SAY_PATH, ASSISTANT_STOP_PATH, ASSISTANT_NEW_PATH, ASSISTANT_PAST_PATH, ASSISTANT_REOPEN_PATH,
  ASSISTANT_UNDO_PATH, ASSISTANT_DEED_PATH, ASSISTANT_KEEP_PATH, ASSISTANT_FORM_PATH,
];

/** 说的时候窗口里开着什么：「这条」「这几条」「这句」照它认。没有的不写 */
export interface AssistantPlace {
  /** 哪一页，窗口上写的名字 */
  page?: string;
  item?: number;
  /** 知识库的主题、条目 */
  topic?: string;
  /** 主题页上点着的那一句 */
  claim?: string;
  prompt?: number;
  /** 助手写的一份报告 */
  report?: number;
  /** 助手改过的一批 */
  edit?: number;
  /** 列表里选中的几条 */
  picked?: number[];
  /** 选中的一段字 */
  quote?: string;
  /** 选中的字在报告里的：那一段开头的几十个字。改的是哪一段照它认 */
  passage?: string;
}

/** 指着一批改动里的一处写的一句：row 是哪一处（EditRow），title 是那条收藏、那一类叫什么 */
export interface AssistantNote {
  row: number;
  title: string;
  text: string;
}

/** think 等模型想；search 在找，what 是找什么；web 在上网搜，what 是搜什么；read 在读，what 是标题；tree 在看知识树；write 在写报告、check 在核对它、revise 在改它的一段，what 是题目；
 *  change 在改收藏、分类；sort 在归一遍类；act 在替他点，what 是哪一样；
 *  一起整理（知识库第 42 张）：alike 在全部收藏里找讲同一件事的，weigh 在逐条看找到的，what 是几条；page 在写那一页，what 是题目；proof 在逐句对原文 */
const DOINGS = ['think', 'search', 'web', 'read', 'tree', 'write', 'check', 'revise', 'change', 'sort', 'act', 'alike', 'weigh', 'page', 'proof'] as const;
export interface AssistantDoing {
  kind: (typeof DOINGS)[number];
  what: string | null;
  /** 正在写、核对、修改的是哪一份报告 */
  report: number | null;
  /** 正在归一遍类的：是哪一批，一共 total 条看了 seen 条 */
  sort?: { edit: number; seen: number; total: number };
}

/** running 正在答；stopped 用户停下的，或者答到一半 himind 关了；failed 没答成，problem 写着为什么 */
const STATES = ['running', 'done', 'stopped', 'failed'] as const;
/** can 这一句改过东西，撤得回去；done 已经撤了 */
const UNDOS = ['can', 'done'] as const;
export interface AssistantLine {
  id: number;
  said: string;
  askedAt: Date;
  state: (typeof STATES)[number];
  /** 说到哪一条写着 [[编号]] 或 [[编号|原话]]，编号在 refs 里查 */
  answer: string;
  problem: string | null;
  /** 说的时候选中的那段字 */
  quote: string | null;
  /** 带着的几处标注；没带的不写 */
  notes?: AssistantNote[];
  /** 正在做哪一步；已经在写、答完了是 null */
  doing: AssistantDoing | null;
  refs: AssistantRef[];
  /** 没改过东西、撤不了的是 null */
  undo: (typeof UNDOS)[number] | null;
  /** 改了收藏、分类的：是哪一批、几处 */
  edit?: EditSummary;
  /** 替他点的几样，照先后；没有的不写 */
  deeds?: AssistantDeed[];
  /** 摆出来等他点的一屏；没有的、已经交出去的不写 */
  form?: AssistantForm;
  /** 他交出去的那一屏里选了什么；这一句不是交一屏的不写 */
  chosen?: FormChosen[];
  /** 点了「存到知识库」没想成的：再来一回照这几条 */
  keep?: AssistantKeep;
  /** 他可能会回的几句，点一句就当他说的；没有的不写 */
  replies?: string[];
}

/** 一起整理哪几条收藏；topic 是补进知识库里已经有的那一页 */
export interface AssistantKeep {
  items: readonly number[];
  topic?: string;
}

/** 收起来的一段聊天：头一句、最后一句是什么时候说的 */
export interface AssistantClosed {
  id: number;
  said: string;
  at: Date;
}

export interface AssistantApi {
  /** 现在这段，从早到晚；还没说过的是空的 */
  lines(): Promise<Result<AssistantLine[]>>;
  line(id: number): Promise<Result<AssistantLine>>;
  /** 没选模型 reason 是 unset。notes 是指着同一批改动里的几处，照着重做；带着它的，text 可以是空的 */
  say(text: string, place: AssistantPlace, notes?: readonly AssistantNote[]): Promise<Result<AssistantLine>>;
  /** 停下正在答的，已经写出来的留着 */
  stop(): Promise<Result<AssistantLine[]>>;
  /** 新对话：现在这段收起来 */
  fresh(): Promise<Result<AssistantLine[]>>;
  /** 收起来的几段，最近说过的在前 */
  past(): Promise<Result<AssistantClosed[]>>;
  /** 接着收起来的那一段说，现在这段收起来 */
  reopen(id: number): Promise<Result<AssistantLine[]>>;
  /** 撤掉这一句改的；后来又改过的不撤，照后台的话 */
  undo(id: number): Promise<Result<AssistantLine[]>>;
  /** 点了它备好的、做过的一样，回那一句。已经点过的、撤不回去的照后台的话 */
  pick(deed: number, choice: DeedChoice): Promise<Result<AssistantLine>>;
  /** 一起整理这几条收藏：它去读、去找，摆出一屏来问。topic 是要补进去的那一页 */
  keep(items: readonly number[], topic?: string): Promise<Result<AssistantLine>>;
  /** 交出点好的一屏，text 是他自己写的一句；touched 是他动手点过的几样，没动过的是助手摆好的 */
  fill(form: number, picks: FormPicks, touched: readonly string[], text: string): Promise<Result<AssistantLine>>;
}

export function assistantApi({ get, send }: Pick<ImportWire, 'get' | 'send'>): AssistantApi {
  const talk = (path: string, body: object = {}) => send('POST', path, body, parseTalk, '聊天');
  return {
    lines: () => get(ASSISTANT_PATH, [], parseTalk, '聊天'),
    line: (id) => get(ASSISTANT_LINE_PATH, [`id=${id}`], parseLine, '回答'),
    say(text, place, notes = []) {
      const pointed = notes.map((one) => ({ row: one.row, text: one.text }));
      return send('POST', ASSISTANT_SAY_PATH, { text, place, ...(pointed.length && { notes: pointed }) }, parseLine, '回答');
    },
    stop: () => talk(ASSISTANT_STOP_PATH),
    fresh: () => talk(ASSISTANT_NEW_PATH),
    past: () => get(ASSISTANT_PAST_PATH, [], parsePast, '收起的聊天'),
    reopen: (id) => talk(ASSISTANT_REOPEN_PATH, { id }),
    undo: (id) => talk(ASSISTANT_UNDO_PATH, { id }),
    pick: (id, choice) => send('POST', ASSISTANT_DEED_PATH, { id, choice }, parseLine, '回答'),
    keep: (items, topic) => send('POST', ASSISTANT_KEEP_PATH, { items, ...(topic && { topic }) }, parseLine, '回答'),
    fill: (id, picks, touched, text) => send('POST', ASSISTANT_FORM_PATH, { id, picks, touched, text }, parseLine, '回答'),
  };
}

export const parseTalk = (body: unknown) => (isFields(body) ? every(body.lines, parseLine) : null);

export function parseLine(raw: unknown): AssistantLine | null {
  if (!isFields(raw) || !isInteger(raw.id) || typeof raw.said !== 'string' || typeof raw.answer !== 'string') return null;
  const askedAt = parseTime(raw.asked_at), state = known(STATES, raw.state), refs = every(raw.refs, parseRef);
  if (!askedAt || !state || !refs) return null;
  const edit = parseEditSummary(raw.edit), notes = every(raw.notes, parseNote), deeds = every(raw.deeds, parseDeed);
  const form = parseForm(raw.form), chosen = every(raw.chosen, parseChosen), keep = parseKeep(raw.keep);
  const replies = every(raw.replies, words);
  return {
    id: raw.id, said: raw.said, askedAt, state, answer: raw.answer, problem: words(raw.problem), quote: words(raw.quote), doing: parseDoing(raw.doing), refs,
    undo: known(UNDOS, raw.undo), ...(edit && { edit }), ...(notes?.length && { notes }), ...(deeds?.length && { deeds }),
    ...(form && { form }), ...(chosen?.length && { chosen }), ...(keep && { keep }), ...(replies?.length && { replies }),
  };
}

function parseKeep(raw: unknown): AssistantKeep | null {
  const items = isFields(raw) ? every(raw.items, (one) => (isInteger(one) ? one : null)) : null, topic = isFields(raw) ? words(raw.topic) : null;
  return items?.length ? { items, ...(topic && { topic }) } : null;
}

const parseNote = (raw: unknown): AssistantNote | null =>
  isFields(raw) && isInteger(raw.row) && typeof raw.text === 'string' ? { row: raw.row, title: words(raw.title) ?? '', text: raw.text } : null;

function parseDoing(raw: unknown): AssistantDoing | null {
  if (!isFields(raw)) return null;
  const { what, report, edit, seen, total } = raw, kind = known(DOINGS, raw.kind);
  return kind && {
    kind, what: words(what), report: isInteger(report) ? report : null,
    ...(isInteger(edit) && isInteger(seen) && isInteger(total) && { sort: { edit, seen, total } }),
  };
}

export const parsePast = (body: unknown) =>
  isFields(body)
    ? every(body.talks, (raw): AssistantClosed | null => {
        if (!isFields(raw) || !isInteger(raw.id) || typeof raw.said !== 'string') return null;
        const at = parseTime(raw.at);
        return at ? { id: raw.id, said: raw.said, at } : null;
      })
    : null;
