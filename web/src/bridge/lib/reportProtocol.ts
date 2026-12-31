// 助手写的报告用的路和回话的格式（助手第 06 张），照后台的 app/Sources/Shared/ReportAPI.swift 写；样例在 app/Tests/Samples/WindowMessages.json。
// 在聊天里说一句就开始写，写到哪了隔一会儿问一次（one）；写好、停下、改了一段、撤了、改了名、进出废纸篓，外框推一声「assistant」。
import { every, known, words } from './assistantRead';
import { isFields, isInteger, parseItems, parseTime, type Item } from './protocol';
import type { ExportWire } from './exportProtocol';
import { parseSaved } from './saveProtocol';
import type { Result } from './shell';

export const REPORTS_PATH = '/v1/assistant/reports';
export const REPORT_PATH = '/v1/assistant/report';
export const REPORT_RENAME_PATH = '/v1/assistant/report/rename';
export const REPORT_REMOVE_PATH = '/v1/assistant/report/remove';
export const REPORT_RESTORE_PATH = '/v1/assistant/report/restore';
export const REPORT_PURGE_PATH = '/v1/assistant/report/purge';
export const REPORT_UNDO_PATH = '/v1/assistant/report/undo';
export const REPORT_PATHS = [
  REPORTS_PATH, REPORT_PATH, REPORT_RENAME_PATH, REPORT_REMOVE_PATH, REPORT_RESTORE_PATH, REPORT_PURGE_PATH, REPORT_UNDO_PATH,
];
/** 题目最多几个字（后台的 ReportAPI.maxTitle） */
export const MAX_REPORT_TITLE = 60;

/** writing 正在写；stopped 用户停下的，或者写到一半 himind 关了；failed 没写成。后两样留着已经写出来的 */
const STATES = ['writing', 'done', 'stopped', 'failed'] as const;
export type ReportState = (typeof STATES)[number];

export interface ReportSummary {
  id: number;
  title: string;
  state: ReportState;
  beganAt: Date;
  /** 开头那段答，去掉了记号；还没写出来的是 null */
  lead: string | null;
  /** 用了几条 */
  used: number;
}

/** 写过的，新的在前；废纸篓里的，刚移进去的在前 */
export interface ReportShelf {
  reports: ReportSummary[];
  trashed: ReportSummary[];
}

/** 从收藏、提示词里拿来的一张图、一段视频；key 在 sources 里查 */
export interface ReportFigure {
  key: string;
  /** 图下面的字 */
  text: string;
  film: boolean;
  /** 图本身、能放的视频；视频在电脑上没有的是 null */
  src: string | null;
  /** 视频的封面 */
  poster: string | null;
  width: number | null;
  height: number | null;
}

export interface ReportPoint {
  text: string;
  /** 紧跟着这一步、这一点的图 */
  figures: ReportFigure[];
  changing?: true;
}

/** 一块正文。字里指着哪一条写成 [[编号]]、[[编号|原话]]，加粗写成 **字**。changing 是助手正在改它；只改一步步里的一步的，写在那一步上 */
export type ReportBlock = (
  | { kind: 'heading' | 'text'; text: string }
  | { kind: 'list'; ordered: boolean; items: ReportPoint[] }
  | { kind: 'table'; head: string[]; rows: string[][] }
  | { kind: 'figures'; figures: ReportFigure[] }
) & { changing?: true };

const GROUPS = ['knowledge', 'item', 'github', 'prompt', 'web'] as const;
const KINDS = ['item', 'topic', 'entry', 'prompt', 'report', 'web'] as const;

/** 凭它写的一条 */
export interface ReportSource {
  key: string;
  group: (typeof GROUPS)[number];
  kind: (typeof KINDS)[number];
  title: string;
  /** 主题在知识树的哪儿、提示词用在哪个模型、网页是哪个网站的 */
  note: string | null;
  /** 收藏、提示词的编号 */
  id: number | null;
  /** 收藏现在的样子 */
  item: Item | null;
  /** 已经删了，点不开 */
  gone: boolean;
  /** 网页的网址；别的不写 */
  url?: string;
}

export interface Report {
  id: number;
  title: string;
  /** 用户当时说的那句 */
  asked: string;
  state: ReportState;
  /** 写完了，正在回原文里逐句核对 */
  checking: boolean;
  problem: string | null;
  beganAt: Date;
  /** 让助手改过几处，都撤得回去 */
  edits: number;
  blocks: ReportBlock[];
  /** 第几条就是正文里的几号；正在写的是交给模型的全部 */
  sources: ReportSource[];
}

export interface ReportsApi {
  list(): Promise<Result<ReportShelf>>;
  /** 没有这一份、在废纸篓里 reason 是 gone */
  one(id: number): Promise<Result<Report>>;
  rename(id: number, title: string): Promise<Result<ReportShelf>>;
  /** 移到废纸篓；放回来；彻底删除废纸篓里的这几份 */
  remove(id: number): Promise<Result<ReportShelf>>;
  restore(id: number): Promise<Result<ReportShelf>>;
  purge(ids: readonly number[]): Promise<Result<ReportShelf>>;
  /** 撤掉最近改的一处。没有可撤的 reason 是 gone，正在改的照后台的话 */
  undo(id: number): Promise<Result<ReportShelf>>;
  /** 在访达中显示另存的那份 MD */
  reveal(id: number): Promise<Result<{ path: string }>>;
}

export function reportsApi({ get, send, ask, read }: ExportWire): ReportsApi {
  return {
    list: () => get(REPORTS_PATH, [], parseReports, '报告'),
    one: (id) => get(REPORT_PATH, [`id=${id}`], parseReport, '报告'),
    rename: (id, title) => send('POST', REPORT_RENAME_PATH, { id, title }, parseReports, '报告'),
    remove: (id) => send('POST', REPORT_REMOVE_PATH, { id }, parseReports, '报告'),
    restore: (id) => send('POST', REPORT_RESTORE_PATH, { id }, parseReports, '报告'),
    purge: (ids) => send('POST', REPORT_PURGE_PATH, { ids }, parseReports, '报告'),
    undo: (id) => send('POST', REPORT_UNDO_PATH, { id }, parseReports, '报告'),
    reveal: async (item) => read('reveal', await ask((id) => ({ type: 'reveal', id, what: 'report', item })), parseSaved, '文件位置'),
  };
}

export function parseReports(body: unknown): ReportShelf | null {
  if (!isFields(body)) return null;
  const reports = every(body.reports, parseSummary), trashed = every(body.trashed, parseSummary);
  return reports && trashed && { reports, trashed };
}

function parseSummary(raw: unknown): ReportSummary | null {
  if (!isFields(raw) || !isInteger(raw.id) || typeof raw.title !== 'string') return null;
  const state = known(STATES, raw.state), beganAt = parseTime(raw.began_at);
  return state && beganAt && { id: raw.id, title: raw.title, state, beganAt, lead: words(raw.lead), used: isInteger(raw.used) ? raw.used : 0 };
}

export function parseReport(raw: unknown): Report | null {
  if (!isFields(raw) || !isInteger(raw.id) || typeof raw.title !== 'string' || typeof raw.asked !== 'string') return null;
  const state = known(STATES, raw.state), beganAt = parseTime(raw.began_at), blocks = every(raw.blocks, parseBlock), sources = every(raw.sources, parseSource);
  if (!state || !beganAt || !blocks || !sources) return null;
  const { id, title, asked } = raw, edits = isInteger(raw.edits) ? raw.edits : 0;
  return { id, title, asked, state, checking: raw.checking === true, problem: words(raw.problem), beganAt, edits, blocks, sources };
}

const text = (raw: unknown) => (typeof raw === 'string' ? raw : null);

function parseBlock(raw: unknown): ReportBlock | null {
  if (!isFields(raw)) return null;
  const block = parseShape(raw);
  return block && raw.changing === true ? { ...block, changing: true } : block;
}

function parseShape(raw: Record<string, unknown>): ReportBlock | null {
  switch (raw.kind) {
    case 'heading':
    case 'text': return typeof raw.text === 'string' ? { kind: raw.kind, text: raw.text } : null;
    case 'list': {
      const items = every(raw.items, parsePoint);
      return items && { kind: 'list', ordered: raw.ordered === true, items };
    }
    case 'table': {
      const head = every(raw.head, text), rows = every(raw.rows, (row) => every(row, text));
      return head && rows && { kind: 'table', head, rows };
    }
    case 'figures': {
      const figures = every(raw.figures, parseFigure);
      return figures && { kind: 'figures', figures };
    }
    default: return null;
  }
}

function parsePoint(raw: unknown): ReportPoint | null {
  if (!isFields(raw) || typeof raw.text !== 'string') return null;
  const figures = raw.figures === undefined ? [] : every(raw.figures, parseFigure);
  return figures && { text: raw.text, figures, ...(raw.changing === true && { changing: true }) };
}

function parseFigure(raw: unknown): ReportFigure | null {
  if (!isFields(raw) || typeof raw.key !== 'string' || typeof raw.text !== 'string') return null;
  const size = (value: unknown) => (isInteger(value) && value > 0 ? value : null);
  return {
    key: raw.key, text: raw.text, film: raw.film === true, src: words(raw.src), poster: words(raw.poster), width: size(raw.width), height: size(raw.height),
  };
}

function parseSource(raw: unknown): ReportSource | null {
  if (!isFields(raw) || typeof raw.key !== 'string' || typeof raw.title !== 'string') return null;
  const group = known(GROUPS, raw.group), kind = known(KINDS, raw.kind), item = raw.item === undefined ? null : parseItems({ items: [raw.item] })?.[0];
  if (!group || !kind || item === undefined) return null;
  const url = words(raw.url), id = isInteger(raw.id) ? raw.id : null;
  return { key: raw.key, group, kind, title: raw.title, note: words(raw.note), id, item, gone: raw.gone === true, ...(url && { url }) };
}
