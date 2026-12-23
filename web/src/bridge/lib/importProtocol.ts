// 导入旧推文数据库用的路和回话的格式（第 1 段第 35 张工单），照后台的 app/Sources/Shared/ImportAPI.swift 写；样例在 app/Tests/Samples/WindowMessages.json。
// 设置「资料库」里点「导入旧推文」：先叫外框弹面板选旧库文件（twitter.db），再叫后台开始导；后台一批批导，网页隔一会儿问一次导到哪了。
// 一个对话导成一条收藏（done / total 数的是对话），himind 里本来就有的不动（existing），读不懂的跳过（unreadable）。
// 字段名在线上用下划线；有一处读不懂就整个算读不懂。shell.ts 把它要的几样（要一回、发一回、叫外框弹面板）交过来。
import { isCount, isFields } from './protocol';
import type { Result } from './shell';

export const IMPORT_PATH = '/v1/import/tweets';
export const IMPORT_START_PATH = '/v1/import/tweets/start';
export const IMPORT_PAUSE_PATH = '/v1/import/tweets/pause';
export const IMPORT_PATHS = [IMPORT_PATH, IMPORT_START_PATH, IMPORT_PAUSE_PATH];

export const IMPORT_PHASES = ['idle', 'running', 'done', 'failed'] as const;
export type ImportPhase = (typeof IMPORT_PHASES)[number];

export interface OldTweetsImport {
  phase: ImportPhase;
  /** 导的是哪个文件；没导过是 null */
  path: string | null;
  /** 过了几个对话、一共几个 */
  done: number;
  total: number;
  /** 新添进 himind 的、本来就有的、读不懂没导的 */
  added: number;
  existing: number;
  unreadable: number;
  paused: boolean;
  /** 停住了为什么 */
  message: string | null;
}

/** 导入旧推文（WindowShell.oldTweets）：现在怎样、选文件、开始、暂停和接着 */
export interface ImportApi {
  state(): Promise<Result<OldTweetsImport>>;
  /** 叫外框弹面板选旧推文数据库文件，点了取消是 null */
  pick(): Promise<Result<string | null>>;
  start(path: string): Promise<Result<OldTweetsImport>>;
  pause(paused: boolean): Promise<Result<OldTweetsImport>>;
}

export interface ImportWire {
  get<T>(path: string, params: (string | null)[], parse: (body: unknown) => T | null, what: string): Promise<Result<T>>;
  send<T>(method: 'PUT' | 'POST', path: string, body: unknown, parse: (body: unknown) => T | null, what: string): Promise<Result<T>>;
  pick(): Promise<Result<string | null>>;
}

export function importApi({ get, send, pick }: ImportWire): ImportApi {
  return {
    state: () => get(IMPORT_PATH, [], parseImport, '导入'),
    pick,
    start: (path) => send('POST', IMPORT_START_PATH, { path }, parseImport, '导入'),
    pause: (paused) => send('POST', IMPORT_PAUSE_PATH, { paused }, parseImport, '导入'),
  };
}

const text = (value: unknown): string | null | undefined =>
  value === undefined || value === null ? null : typeof value === 'string' && value.length > 0 ? value : undefined;

export function parseImport(body: unknown): OldTweetsImport | null {
  if (!isFields(body)) return null;
  const phase = IMPORT_PHASES.find((one) => one === body.phase);
  const { done, total, added, existing, unreadable, paused } = body;
  if (!phase || ![done, total, added, existing, unreadable].every(isCount) || typeof paused !== 'boolean') return null;
  const path = text(body.path);
  const message = text(body.message);
  if (path === undefined || message === undefined) return null;
  return { phase, path, done: done as number, total: total as number, added: added as number, existing: existing as number, unreadable: unreadable as number, paused, message };
}
