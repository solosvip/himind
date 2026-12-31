// 助手改过的（助手第 07 张）：用户说一句，改的算一批，一批里一处一行，每处撤得回去、撤了能再改一次。
// 照后台的 app/Sources/Shared/EditAPI.swift 写；样例在 app/Tests/Samples/WindowMessages.json。正在归类的每看完一趟、撤了、再改了，外框推一声「assistant」。
import { every, known, parseRef, words, type AssistantRef, type EditSpot } from './assistantRead';
import type { ImportWire } from './importProtocol';
import { isFields, isInteger, parseTime } from './protocol';
import type { Result } from './shell';

export const EDITS_PATH = '/v1/assistant/edits';
export const EDIT_PATH = '/v1/assistant/edit';
export const EDIT_UNDO_PATH = '/v1/assistant/edit/undo';
export const EDIT_REDO_PATH = '/v1/assistant/edit/redo';
export const EDIT_PICK_PATH = '/v1/assistant/edit/pick';
/** 一回最多要几批（后台的 EditAPI.mostListed） */
export const MOST_EDITS = 2000;
export const EDIT_PATHS = [EDITS_PATH, EDIT_PATH, EDIT_UNDO_PATH, EDIT_REDO_PATH, EDIT_PICK_PATH];

/** sort 是把一片收藏归一遍类；change 是点名改的；check 是每日检查列的（checkProtocol.ts） */
const KINDS = ['sort', 'change', 'check'] as const;
/** running 正在做；stopped 用户停下的，或者做到一半 himind 关了；failed 中途没问通。后两样已经改了的照样算数 */
const STATES = ['running', 'done', 'stopped', 'failed'] as const;
export type EditState = (typeof STATES)[number];
export type { EditSpot };

export interface EditSummary {
  id: number;
  kind: (typeof KINDS)[number];
  title: string;
  /** 用户说的哪一句叫它改的；每日检查的、那段聊天没有了的是 null */
  said: string | null;
  state: EditState;
  beganAt: Date;
  /** 改了几处；撤了几处；拿不准、没动的几处 */
  done: number;
  undone: number;
  unsure: number;
  /** 只改了知识库里的一处、东西还在的：直接去那一页那一句 */
  at?: EditSpot;
}

/** 改过的，新的在前；total 是一共几批 */
export interface EditList {
  batches: EditSummary[];
  total: number;
}

/** 说到的一个分类：id 是它现在的编号，已经没有了是 null；name、up 是那时候叫什么、在哪个分类下面 */
export interface EditPlace {
  id: number | null;
  name: string;
  up: string | null;
}

/** 改的是知识库里的：在哪一页（没有了的 topic 是 null，name 是那时候叫什么），说的是哪一句，或者整段的正文里换了几个字（哪一节、哪一段） */
export interface EditKnown extends Omit<EditSpot, 'topic'> {
  topic: string | null;
  name: string;
  said: string | null;
  section: string | null;
  passage: string | null;
}

/** 改的是哪条提示词；彻底没有了的 id 是 null */
export interface EditPrompt {
  id: number | null;
  title: string;
}

/** 凭哪条收藏的哪句原话；收藏不在了的只剩那句话 */
export interface EditQuote {
  item: AssistantRef | null;
  text: string;
}

/**
 * filed 放在哪几类；starred、read、trashed 看 on；reason 收藏原因。从 made 起是改分类自己的。
 * 知识库的（known）、提示词的（prompt）也用这几种，原来的在 was、现在的在 text：worded 改了一句或几个字，marked 改标记，noted 改简介
 */
const ROWS = ['filed', 'starred', 'read', 'trashed', 'reason', 'made', 'renamed', 'noted', 'moved', 'merged', 'removed', 'worded', 'marked'] as const;
/** unsure 拿不准，没动，等用户点放哪。每日检查列的：asked 还没改，等用户点；declined 用户点了不改 */
const ROW_STATES = ['done', 'undone', 'unsure', 'asked', 'declined'] as const;

export interface EditRow {
  id: number;
  kind: (typeof ROWS)[number];
  state: (typeof ROW_STATES)[number];
  /** 哪条收藏；改分类自己的是 null */
  item: number | null;
  /** 改的是哪一类 */
  place: EditPlace | null;
  /** 从哪几类拿出来的、放进了哪几类；moved 是原来在哪一类下面、挪到哪一类下面，merged 是并进了哪一类 */
  from: EditPlace[];
  to: EditPlace[];
  /** 拿不准的：像的那几类。用户点过的也留着 */
  options: EditPlace[];
  on: boolean;
  /** 新名字、新说明、哪个收藏原因 */
  text: string | null;
  was: string | null;
  known: EditKnown | null;
  prompt: EditPrompt | null;
  quote: EditQuote | null;
  /** 原来是用户自己放的、自己改的 */
  mine: boolean;
  why: string | null;
  /** 照他在这一处写的哪句标注改过，现在还是那样的 */
  note: string | null;
}

export interface EditBatch {
  id: number;
  kind: EditSummary['kind'];
  title: string;
  state: EditState;
  problem: string | null;
  beganAt: Date;
  /** 归类的：一共几条、看了几条 */
  total: number;
  seen: number;
  /** 归类的：开始的时候里面有几条没分类；每一类直接放着几条，没写的是 0 */
  unsorted: number;
  counts: ReadonlyMap<number, number>;
  /** 每日检查的：这一回看了什么 */
  looked: EditLooked | null;
  rows: EditRow[];
}

/** 看了几条新收藏、几条新提示词、知识库里新写的几句；more 是一回看不完，剩下的下回接着 */
export interface EditLooked {
  items: number;
  prompts: number;
  claims: number;
  more: boolean;
}

/** kept 是没动的几处：后来又被改过，或者那一类没有了 */
export interface EditDone {
  batch: EditBatch;
  kept: number[];
}

export interface EditsApi {
  /** all 不写是最近 50 批 */
  list(all?: boolean): Promise<Result<EditList>>;
  /** 没有这一批 reason 是 gone */
  one(id: number): Promise<Result<EditBatch>>;
  /** 撤掉；rows 不写是整批 */
  undo(batch: number, rows?: readonly number[]): Promise<Result<EditDone>>;
  /** 撤了的再改一次 */
  redo(batch: number, rows?: readonly number[]): Promise<Result<EditDone>>;
  /** 拿不准的放进哪一类；null 是又不放了 */
  pick(row: number, category: number | null): Promise<Result<EditDone>>;
}

export function editsApi({ get, send }: Pick<ImportWire, 'get' | 'send'>): EditsApi {
  const turn = (path: string) => (batch: number, rows?: readonly number[]) => send('POST', path, { batch, ...(rows && { rows }) }, parseDone, '改动');
  return {
    list: (all = false) => get(EDITS_PATH, all ? [`limit=${MOST_EDITS}`] : [], parseEdits, '改动'),
    one: (id) => get(EDIT_PATH, [`id=${id}`], parseBatch, '改动'),
    undo: turn(EDIT_UNDO_PATH),
    redo: turn(EDIT_REDO_PATH),
    pick: (row, category) => send('POST', EDIT_PICK_PATH, { row, ...(category !== null && { category }) }, parseDone, '改动'),
  };
}

export function parseEdits(body: unknown): EditList | null {
  const batches = isFields(body) && every(body.batches, parseEditSummary);
  return batches && isFields(body) && isInteger(body.total) ? { batches, total: body.total } : null;
}

/** 一批最上面那几样，名单里的和一批自己的一样 */
function parseHead(raw: unknown) {
  if (!isFields(raw) || !isInteger(raw.id) || typeof raw.title !== 'string') return null;
  const kind = known(KINDS, raw.kind), state = known(STATES, raw.state), beganAt = parseTime(raw.began_at);
  return kind && state && beganAt && { id: raw.id, kind, title: raw.title, state, beganAt };
}

const count = (value: unknown) => (isInteger(value) && value > 0 ? value : 0);

export function parseEditSummary(raw: unknown): EditSummary | null {
  const head = parseHead(raw);
  if (!head) return null;
  const { said, done, undone, unsure, at } = raw as Record<string, unknown>;
  const spot = isFields(at) && typeof at.topic === 'string' && { topic: at.topic, claim: words(at.claim) };
  return { ...head, said: words(said), done: count(done), undone: count(undone), unsure: count(unsure), ...(spot && { at: spot }) };
}

export function parseBatch(raw: unknown): EditBatch | null {
  const head = parseHead(raw);
  if (!head) return null;
  const { problem, total, seen, unsorted, counts, looked, rows } = raw as Record<string, unknown>;
  const had = every(counts, (one) => (isFields(one) && isInteger(one.category) && isInteger(one.count) ? ([one.category, one.count] as const) : null));
  const all = every(rows, parseRow);
  if (!had || !all) return null;
  return {
    ...{ ...head, problem: words(problem), total: count(total), seen: count(seen), unsorted: count(unsorted), counts: new Map(had), rows: all },
    looked: isFields(looked) ? { items: count(looked.items), prompts: count(looked.prompts), claims: count(looked.claims), more: looked.more === true } : null,
  };
}

const parsePlace = (raw: unknown): EditPlace | null =>
  isFields(raw) && typeof raw.name === 'string' ? { id: isInteger(raw.id) ? raw.id : null, name: raw.name, up: words(raw.up) } : null;

const parseKnown = (raw: unknown): EditKnown | null =>
  isFields(raw) && typeof raw.name === 'string'
    ? { topic: words(raw.topic), name: raw.name, claim: words(raw.claim), said: words(raw.said), section: words(raw.section), passage: words(raw.passage) }
    : null;

const parsePrompt = (raw: unknown): EditPrompt | null =>
  isFields(raw) && typeof raw.title === 'string' ? { id: isInteger(raw.id) ? raw.id : null, title: raw.title } : null;

const parseQuote = (raw: unknown): EditQuote | null =>
  isFields(raw) && typeof raw.text === 'string' ? { item: parseRef(raw.item), text: raw.text } : null;

/** 没写是 null；写了读不懂是 undefined，那一处就不认 */
function maybe<T>(raw: unknown, read: (one: unknown) => T | null): T | null | undefined {
  return raw === undefined ? null : (read(raw) ?? undefined);
}

function parseRow(raw: unknown): EditRow | null {
  if (!isFields(raw) || !isInteger(raw.id)) return null;
  const kind = known(ROWS, raw.kind), state = known(ROW_STATES, raw.state), place = maybe(raw.place, parsePlace);
  const at = maybe(raw.known, parseKnown), prompt = maybe(raw.prompt, parsePrompt), quote = maybe(raw.quote, parseQuote);
  const from = every(raw.from, parsePlace), to = every(raw.to, parsePlace), options = every(raw.options, parsePlace);
  if (!kind || !state || !from || !to || !options || [place, at, prompt, quote].includes(undefined)) return null;
  const { id, item, on, text, was, mine, why, note } = raw;
  return {
    ...{ id, kind, state, from, to, options, text: words(text), was: words(was), why: words(why), note: words(note) },
    ...{ place: place ?? null, known: at ?? null, prompt: prompt ?? null, quote: quote ?? null },
    ...{ item: isInteger(item) ? item : null, on: on === true, mine: mine === true },
  };
}

export function parseDone(raw: unknown): EditDone | null {
  if (!isFields(raw)) return null;
  const batch = parseBatch(raw.batch), kept = every(raw.kept, (one) => (isInteger(one) ? one : null));
  return batch && kept && { batch, kept };
}
