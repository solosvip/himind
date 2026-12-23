// 从备份还原用的路和回话的格式（第 1 段第 30 张工单），照后台的 app/Sources/Shared/RestoreAPI.swift 写；样例在 app/Tests/Samples/WindowMessages.json。
// 先「找一找」：填备份在哪、备份密码，后台打开那份备份看最近一份是什么时候的；再「开始」同样的正文。
// 还原分几步走（phase）：拿回数据库 → 后台重开一下换上 → 从新到旧下收藏里的文件 → 逐个核对 → 好了；拿回数据库没成是 failed。
// 备份密码、服务器密码、对象存储的钥匙只往后台送。字段名在线上用下划线、时间是 ISO 8601；有一处读不懂就整个算读不懂。
import { remoteBody, type RemoteFields } from './backupProtocol';
import { isCount, isFields, parseTime } from './protocol';
import type { Result } from './shell';

export const RESTORE_PATH = '/v1/backup/restore';
export const RESTORE_CHECK_PATH = '/v1/backup/restore/check';
export const RESTORE_START_PATH = '/v1/backup/restore/start';
export const RESTORE_PAUSE_PATH = '/v1/backup/restore/pause';
export const RESTORE_PATHS = [RESTORE_PATH, RESTORE_CHECK_PATH, RESTORE_START_PATH, RESTORE_PAUSE_PATH];

export const RESTORE_PHASES = ['idle', 'database', 'restart', 'files', 'verify', 'done', 'failed'] as const;
export type RestorePhase = (typeof RESTORE_PHASES)[number];
/** 正在还原的几步（暂停着也算）：这期间不备份 */
export const RESTORING: readonly RestorePhase[] = ['database', 'restart', 'files', 'verify'];

export interface Restore {
  phase: RestorePhase;
  /** 不能还原时说为什么（资料库里已经有收藏）；能还原是 null */
  blocked: string | null;
  /** 用的那一份备份是什么时候的 */
  snapshotTime: Date | null;
  /** 收藏下了几条、一共几条 */
  done: number;
  total: number;
  paused: boolean;
  /** 停下来的原因（过一会儿自己再试），没成的原因 */
  message: string | null;
  /** 核对时对不上的几个文件 */
  mismatched: number | null;
  /** 拿回数据库下到几成（0～1） */
  fraction: number | null;
}

/** 找一找的结果：找到了是最近那一份；没找到 ok 是 false，message 说为什么，field 是填错的那一项 */
export interface RestoreChecked {
  ok: boolean;
  message: string | null;
  field: string | null;
  time: Date | null;
  files: number | null;
  bytes: number | null;
  /** 那里有几个资料库的备份（两台 Mac 各用各的，备份整理第 02 张）：各一项，最近备份的在前；只有一个是 null */
  macs: RestoreMac[] | null;
}

/** 那里一个资料库的备份：最近一份是哪台 Mac 写的（升级前备份的没记，null）、什么时候、多少文件多大。开始还原时送 library 挑它 */
export interface RestoreMac {
  library: string;
  name: string | null;
  time: Date;
  files: number | null;
  bytes: number | null;
}

/** 备份在哪：外接硬盘或文件夹（选到「himind备份」本身或它外面那一层都认）、服务器、对象存储（和添加备份的地方填的一样，名字不用填） */
export type RestoreFrom = { kind: 'folder'; path: string } | RemoteFields;

/** 从备份还原（WindowShell.backup.restore）：现在怎样、找一找、开始、暂停和接着 */
export interface RestoreApi {
  state(): Promise<Result<Restore>>;
  check(from: RestoreFrom, password: string): Promise<Result<RestoreChecked>>;
  /** library：查找时回了几个资料库，挑的那个（RestoreMac.library）；不送是那里最近那一份 */
  start(from: RestoreFrom, password: string, library?: string): Promise<Result<Restore>>;
  pause(paused: boolean): Promise<Result<Restore>>;
}

/** 往后台送的正文：备份在哪那几项（不送名字）+ 备份密码（+ 挑了哪个资料库） */
export function restoreBody(from: RestoreFrom, password: string, library?: string): Record<string, string> {
  const where: Record<string, string> = from.kind === 'folder' ? { kind: 'folder', path: from.path } : remoteBody({ ...from, name: '' });
  return { ...where, backup_password: password, ...(library === undefined ? {} : { library }) };
}

const text = (value: unknown): string | null | undefined =>
  value === undefined || value === null ? null : typeof value === 'string' && value.length > 0 ? value : undefined;
const count = (value: unknown): number | null | undefined => (value === undefined || value === null ? null : isCount(value) ? value : undefined);
const time = (value: unknown): Date | null | undefined => (value === undefined || value === null ? null : (parseTime(value) ?? undefined));

export function parseRestore(body: unknown): Restore | null {
  if (!isFields(body)) return null;
  const phase = RESTORE_PHASES.find((one) => one === body.phase);
  const { done, total, paused } = body;
  if (!phase || !isCount(done) || !isCount(total) || typeof paused !== 'boolean') return null;
  const blocked = text(body.blocked);
  const message = text(body.message);
  const snapshotTime = time(body.snapshot_time);
  const mismatched = count(body.mismatched);
  const fraction = body.fraction === undefined || body.fraction === null ? null : typeof body.fraction === 'number' && body.fraction >= 0 && body.fraction <= 1 ? body.fraction : undefined;
  if (blocked === undefined || message === undefined || snapshotTime === undefined || mismatched === undefined || fraction === undefined) return null;
  return { phase, blocked, snapshotTime, done, total, paused, message, mismatched, fraction };
}

export function parseChecked(body: unknown): RestoreChecked | null {
  if (!isFields(body) || typeof body.ok !== 'boolean') return null;
  const message = text(body.message);
  const field = text(body.field);
  const at = time(body.time);
  const files = count(body.files);
  const bytes = count(body.bytes);
  if (message === undefined || field === undefined || at === undefined || files === undefined || bytes === undefined) return null;
  // 找到了要说是什么时候的；没找到要说为什么
  if (body.ok ? at === null : message === null) return null;
  const macs = body.macs === undefined || body.macs === null ? null : Array.isArray(body.macs) ? body.macs.map(parseMac) : undefined;
  if (macs === undefined || macs?.some((one) => one === null)) return null;
  return { ok: body.ok, message, field, time: at, files, bytes, macs: macs as RestoreMac[] | null };
}

function parseMac(raw: unknown): RestoreMac | null {
  if (!isFields(raw) || typeof raw.library !== 'string') return null;
  const name = text(raw.name);
  const at = time(raw.time);
  const files = count(raw.files);
  const bytes = count(raw.bytes);
  if (name === undefined || !at || files === undefined || bytes === undefined) return null;
  return { library: raw.library, name, time: at, files, bytes };
}
