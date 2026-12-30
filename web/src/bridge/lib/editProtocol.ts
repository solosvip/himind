// 助手改过的（助手第 07 张）：用户说一句，改的算一批，一批里一处一行，每处撤得回去、撤了能再改一次。
// 照后台的 app/Sources/Shared/EditAPI.swift 写；样例在 app/Tests/Samples/WindowMessages.json。正在归类的每看完一趟、撤了、再改了，外框推一声「assistant」。
import { every, known, words } from './assistantRead';
import type { ImportWire } from './importProtocol';
import { isFields, isInteger, parseTime } from './protocol';
import type { Result } from './shell';

export const EDITS_PATH = '/v1/assistant/edits';
export const EDIT_PATH = '/v1/assistant/edit';
export const EDIT_UNDO_PATH = '/v1/assistant/edit/undo';
export const EDIT_REDO_PATH = '/v1/assistant/edit/redo';
export const EDIT_PICK_PATH = '/v1/assistant/edit/pick';
export const EDIT_PATHS = [EDITS_PATH, EDIT_PATH, EDIT_UNDO_PATH, EDIT_REDO_PATH, EDIT_PICK_PATH];

/** sort 是把一片收藏归一遍类；change 是点名改的 */
const KINDS = ['sort', 'change'] as const;
/** running 正在做；stopped 用户停下的，或者做到一半 himind 关了；failed 中途没问通。后两样已经改了的照样算数 */
const STATES = ['running', 'done', 'stopped', 'failed'] as const;
export type EditState = (typeof STATES)[number];

export interface EditSummary {
  id: number;
  kind: (typeof KINDS)[number];
  title: string;
  state: EditState;
  beganAt: Date;
  /** 改了几处；撤了几处；拿不准、没动的几处 */
  done: number;
  undone: number;
  unsure: number;
}

/** 说到的一个分类：id 是它现在的编号，已经没有了是 null；name、up 是那时候叫什么、在哪个分类下面 */
export interface EditPlace {
  id: number | null;
  name: string;
  up: string | null;
}

/** filed 放在哪几类；starred、read、trashed 看 on；reason 收藏原因。从 made 起是改分类自己的 */
const ROWS = ['filed', 'starred', 'read', 'trashed', 'reason', 'made', 'renamed', 'noted', 'moved', 'merged', 'removed'] as const;
/** unsure 拿不准，没动，等用户点放哪 */
const ROW_STATES = ['done', 'undone', 'unsure'] as const;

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
  /** 原来是用户自己放的 */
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
  rows: EditRow[];
}

/** kept 是没动的几处：后来又被改过，或者那一类没有了 */
export interface EditDone {
  batch: EditBatch;
  kept: number[];
}

export interface EditsApi {
  /** 改过的，新的在前 */
  list(): Promise<Result<EditSummary[]>>;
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
    list: () => get(EDITS_PATH, [], parseEdits, '改动'),
    one: (id) => get(EDIT_PATH, [`id=${id}`], parseBatch, '改动'),
    undo: turn(EDIT_UNDO_PATH),
    redo: turn(EDIT_REDO_PATH),
    pick: (row, category) => send('POST', EDIT_PICK_PATH, { row, ...(category !== null && { category }) }, parseDone, '改动'),
  };
}

export const parseEdits = (body: unknown) => (isFields(body) ? every(body.batches, parseEditSummary) : null);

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
  const { done, undone, unsure } = raw as Record<string, unknown>;
  return { ...head, done: count(done), undone: count(undone), unsure: count(unsure) };
}

export function parseBatch(raw: unknown): EditBatch | null {
  const head = parseHead(raw);
  if (!head) return null;
  const { problem, total, seen, unsorted, counts, rows } = raw as Record<string, unknown>;
  const had = every(counts, (one) => (isFields(one) && isInteger(one.category) && isInteger(one.count) ? ([one.category, one.count] as const) : null));
  const all = every(rows, parseRow);
  if (!had || !all) return null;
  return { ...head, problem: words(problem), total: count(total), seen: count(seen), unsorted: count(unsorted), counts: new Map(had), rows: all };
}

const parsePlace = (raw: unknown): EditPlace | null =>
  isFields(raw) && typeof raw.name === 'string' ? { id: isInteger(raw.id) ? raw.id : null, name: raw.name, up: words(raw.up) } : null;

function parseRow(raw: unknown): EditRow | null {
  if (!isFields(raw) || !isInteger(raw.id)) return null;
  const kind = known(ROWS, raw.kind), state = known(ROW_STATES, raw.state), place = raw.place === undefined ? null : parsePlace(raw.place);
  const from = every(raw.from, parsePlace), to = every(raw.to, parsePlace), options = every(raw.options, parsePlace);
  if (!kind || !state || !from || !to || !options || (raw.place !== undefined && !place)) return null;
  const { id, item, on, text, mine, why, note } = raw;
  return {
    ...{ id, kind, state, place, from, to, options, text: words(text), why: words(why), note: words(note) },
    ...{ item: isInteger(item) ? item : null, on: on === true, mine: mine === true },
  };
}

export function parseDone(raw: unknown): EditDone | null {
  if (!isFields(raw)) return null;
  const batch = parseBatch(raw.batch), kept = every(raw.kept, (one) => (isInteger(one) ? one : null));
  return batch && kept && { batch, kept };
}
