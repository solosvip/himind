// 从 HiGitHub 导入用的路和回话的格式（GitHub这条线第 06 张），照后台的 app/Sources/Shared/HiGitHubAPI.swift 写；样例在 app/Tests/Samples/WindowMessages.json。
// 设置「高级」里选 HiGitHub 下载的完整导出：先看一眼说清几个新的、几个已有、分类怎么对，用户点了「开始导入」才动。
// 导完以后后台一个个去 GitHub 取说明书（readmes），能暂停。字段名在线上用下划线；有一处读不懂就整个算读不懂。
import { isCount, isFields, parseTime } from './protocol';
import type { ImportWire } from './importProtocol';
import type { Result } from './shell';

export const HIGITHUB_PATH = '/v1/import/higithub';
export const HIGITHUB_LOOK_PATH = '/v1/import/higithub/look';
export const HIGITHUB_START_PATH = '/v1/import/higithub/start';
export const HIGITHUB_READMES_PATH = '/v1/import/higithub/readmes';
export const HIGITHUB_PATHS = [HIGITHUB_PATH, HIGITHUB_LOOK_PATH, HIGITHUB_START_PATH, HIGITHUB_READMES_PATH];

/** 几个项目，其中几个 himind 里已经有了、几个带着中文介绍、几个带着封面图 */
export interface HiGitHubTally {
  total: number;
  had: number;
  intros: number;
  covers: number;
}

/** 看一眼这个文件看到的 */
export interface HiGitHubLook {
  path: string;
  /** 什么时候导出的；文件里没写是 null */
  exportedAt: Date | null;
  /** 在 HiGitHub 墙上的 */
  active: HiGitHubTally;
  /** 在 HiGitHub 里已归档的，用户开了才一起导 */
  archived: HiGitHubTally;
  /** 分类：几个 himind 里有同名的，要新建的叫什么 */
  matched: number;
  fresh: string[];
  /** 读不懂、导不了的几个 */
  unreadable: number;
}

export const HIGITHUB_PHASES = ['idle', 'running', 'done', 'failed'] as const;

export interface HiGitHubImport {
  /** failed 是停住了（message 说为什么）：再选一次同一个文件从停住的地方接着 */
  phase: (typeof HIGITHUB_PHASES)[number];
  total: number;
  done: number;
  /** 新添的、himind 里已经有的（只补它缺的）、读不懂没导的 */
  added: number;
  had: number;
  unreadable: number;
  message: string | null;
  /** 说明书还没取的、取不到的各几个 */
  left: number;
  missing: number;
  /** 用户点了暂停 */
  paused: boolean;
  /** 不是用户暂停、自己停着：为什么，到几点接着 */
  held: string | null;
  until: Date | null;
}

export type ReadmesAction = 'pause' | 'resume' | 'retry';

/** 从 HiGitHub 导入（WindowShell.higithub）：现在怎样、选文件、看一眼、开始、说明书暂停和接着 */
export interface HiGitHubApi {
  read(): Promise<Result<HiGitHubImport>>;
  /** 叫外框弹面板选导出文件，点了取消是 null */
  pick(): Promise<Result<string | null>>;
  look(path: string): Promise<Result<HiGitHubLook>>;
  start(path: string, archived: boolean): Promise<Result<HiGitHubImport>>;
  readmes(action: ReadmesAction): Promise<Result<HiGitHubImport>>;
}

export function higithubApi({ get, send, pick }: ImportWire): HiGitHubApi {
  return {
    read: () => get(HIGITHUB_PATH, [], parseHiGitHub, '导入'),
    pick,
    look: (path) => send('POST', HIGITHUB_LOOK_PATH, { path }, parseHiGitHubLook, '导出文件'),
    start: (path, archived) => send('POST', HIGITHUB_START_PATH, { path, archived }, parseHiGitHub, '导入'),
    readmes: (action) => send('POST', HIGITHUB_READMES_PATH, { action }, parseHiGitHub, '导入'),
  };
}

/** 没有的是 null，读不懂的是 undefined */
const optional = <T,>(value: unknown, read: (value: unknown) => T | null | undefined): T | null | undefined =>
  value === undefined || value === null ? null : (read(value) ?? undefined);
const text = (value: unknown) => (typeof value === 'string' && value ? value : null);

function parseTally(raw: unknown): HiGitHubTally | null {
  if (!isFields(raw)) return null;
  const { total, had, intros, covers } = raw;
  return isCount(total) && isCount(had) && isCount(intros) && isCount(covers) ? { total, had, intros, covers } : null;
}

export function parseHiGitHubLook(body: unknown): HiGitHubLook | null {
  if (!isFields(body) || !text(body.path) || !Array.isArray(body.fresh)) return null;
  const { matched, unreadable, fresh } = body;
  const [active, archived] = [parseTally(body.active), parseTally(body.archived)];
  const exportedAt = optional(body.exported_at, parseTime);
  if (!active || !archived || exportedAt === undefined || !isCount(matched) || !isCount(unreadable)) return null;
  if (!fresh.every((one): one is string => typeof one === 'string')) return null;
  return { path: body.path as string, exportedAt, active, archived, matched, fresh, unreadable };
}

export function parseHiGitHub(body: unknown): HiGitHubImport | null {
  if (!isFields(body)) return null;
  const phase = HIGITHUB_PHASES.find((one) => one === body.phase);
  const { total, done, added, had, unreadable, left, missing, paused } = body;
  if (!phase || typeof paused !== 'boolean') return null;
  if (!isCount(total) || !isCount(done) || !isCount(added) || !isCount(had) || !isCount(unreadable) || !isCount(left) || !isCount(missing)) return null;
  const [message, held] = [optional(body.message, text), optional(body.held, text)];
  const until = optional(body.until, parseTime);
  if (message === undefined || held === undefined || until === undefined) return null;
  return { phase, total, done, added, had, unreadable, message, left, missing, paused, held, until };
}
