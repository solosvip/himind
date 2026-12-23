// 设置「备份」用的路和回话的格式（第 1 段第 27 张工单），照后台的 app/Sources/Shared/BackupAPI.swift 写；样例在 app/Tests/Samples/WindowMessages.json。
// 一个备份密码所有目的地共用：只往后台送（后台存进钥匙串），后台只回设过没有。目的地三种：外接硬盘或本机文件夹、
// 自己的服务器或 NAS（SFTP）、对象存储（阿里云 OSS、腾讯云 COS、别的 S3 兼容的；第 28 张）。服务器密码、对象存储的钥匙也只往后台送。
// 自动备份（第 29 张）：什么时候自动备份（BackupSchedule）、下次大约几点、好久没备份成的目的地（stale）、历史版本（BackupHistory）。
// 恢复演练（第 30 张）：每个目的地上回演练的结果（BackupDrill），点了演练在后面做（running 的 phase 是 drill）。
// 改备份密码（第 30 张）：旧密码、新密码只往后台送；后台在后面一个个目的地换（phase 是 password），没连着的记成还是旧密码（oldPassword），连上以后自动换。
// 字段名在线上用下划线、时间是 ISO 8601；读进来换成网页这边的写法，有一处读不懂就整个算读不懂。
import { isCount, isFields, parseTime } from './protocol';
import { BACKUP_MACS_EXTRA_PATH, type MacExtra } from './macsProtocol';
import type { RestoreApi } from './restoreProtocol';
import { parseTidyCounts, type TidyApi, type TidyCounts } from './tidyProtocol';
import type { Result } from './shell';

export const BACKUP_PATH = '/v1/backup';
export const BACKUP_PASSWORD_PATH = '/v1/backup/password';
export const BACKUP_CHANGE_PASSWORD_PATH = '/v1/backup/password/change';
export const BACKUP_ADD_PATH = '/v1/backup/destinations';
export const BACKUP_TEST_PATH = '/v1/backup/destinations/test';
export const BACKUP_REMOVE_PATH = '/v1/backup/destinations/remove';
export const BACKUP_RUN_PATH = '/v1/backup/run';
export const BACKUP_SCHEDULE_PATH = '/v1/backup/schedule';
export const BACKUP_HISTORY_PATH = '/v1/backup/history';
export const BACKUP_DRILL_PATH = '/v1/backup/drill';
/** 另一台 Mac 也在往同一份写，用户答了它还用不用（备份整理第 02 张）：{choice: retired | separate}，回 Backup */
export const BACKUP_MACS_PATH = '/v1/backup/macs';
export const BACKUP_PATHS = [
  BACKUP_PATH,
  BACKUP_PASSWORD_PATH,
  BACKUP_CHANGE_PASSWORD_PATH,
  BACKUP_ADD_PATH,
  BACKUP_TEST_PATH,
  BACKUP_REMOVE_PATH,
  BACKUP_RUN_PATH,
  BACKUP_SCHEDULE_PATH,
  BACKUP_HISTORY_PATH,
  BACKUP_DRILL_PATH,
  BACKUP_MACS_PATH,
  BACKUP_MACS_EXTRA_PATH,
];

/** 备份密码至少、最多几个字（后台的 BackupAPI.minPassword、maxPassword） */
export const MIN_PASSWORD = 8;
export const MAX_PASSWORD = 200;
/** 目的地的名字最多几个字（后台的 Backups.maxName） */
export const MAX_DEST_NAME = 40;
/** 在选的文件夹里 himind 建的那一层（后台的 BackupAPI.folderName） */
export const BACKUP_FOLDER = 'himind备份';
/** 服务器、对象存储里的文件夹不填时叫这个（后台的 BackupAPI.remoteFolder） */
export const REMOTE_FOLDER = 'himind';

export const DESTINATION_KINDS = ['folder', 'sftp', 's3'] as const;
/** folder 外接硬盘或本机文件夹；sftp 自己的服务器或 NAS；s3 对象存储 */
export type DestinationKind = (typeof DESTINATION_KINDS)[number];

/** 添加服务器（后台的 BackupAPI.add 正文，字段名照线上的写）：端口不填是 22，文件夹不填是 himind（从登录后的家目录算起） */
export interface ServerFields {
  kind: 'sftp';
  name: string;
  host: string;
  port: string;
  user: string;
  /** key 用这台 Mac 的 SSH 钥匙；password 用密码 */
  login: 'key' | 'password';
  password: string;
  folder: string;
}

/** 添加对象存储：阿里云、腾讯云选地域，别的家填地址（endpoint） */
export interface BucketFields {
  kind: 's3';
  name: string;
  provider: 'aliyun' | 'tencent' | 'other';
  region: string;
  endpoint: string;
  bucket: string;
  folder: string;
  key_id: string;
  secret: string;
}

export type RemoteFields = ServerFields | BucketFields;

/** 测试连接的结果：通没通、给人看的一句、填错的是哪一项（RemoteFields 里的字段名；说不准是哪一项时是 null） */
export interface BackupTested {
  ok: boolean;
  message: string;
  field: string | null;
}

export const BACKUP_RESULTS = ['ok', 'partial', 'failed'] as const;
/** ok 成功；partial 备份好了但有些文件读不到；failed 没成 */
export type BackupResult = (typeof BACKUP_RESULTS)[number];

export interface BackupDestination {
  id: string;
  kind: DestinationKind;
  name: string;
  /** 在哪（给人看的）：文件夹是那份备份的完整路径，服务器是「用户@地址:文件夹」，对象存储是「服务商 · 地域 · 存储桶/文件夹」 */
  location: string;
  /** 现在连着没有（外接硬盘拔了是 false；服务器、对象存储一直是 true，备份时连不上再说） */
  reachable: boolean;
  /** 上次备份完是什么时候、结果怎样；还没备份过都是 null */
  lastAt: Date | null;
  lastResult: BackupResult | null;
  lastMessage: string | null;
  /** 上次传了多少字节、新增和变了的文件几个 */
  lastAdded: number | null;
  lastFiles: number | null;
  /** 上次备份成的时间（第 29 张）；还没成过是 null */
  lastOkAt: Date | null;
  /** 3 天没备份成了（只手动的不算） */
  stale: boolean;
  /** 上回恢复演练的结果（第 30 张）；还没演练过是 null */
  drill: BackupDrill | null;
  /** 改备份密码时没连着，这里还是旧密码（第 30 张）：连上以后备份前自动换成新的 */
  oldPassword: boolean;
  /** 另一台 Mac 也在往这里写同一个资料库（备份整理第 02 张）：清理停着，等用户答；没有是 null */
  other: BackupOther | null;
}

/** 另一台 Mac：它叫什么（电脑名）、它最新那一份什么时候 */
export interface BackupOther {
  name: string;
  at: Date;
}

/** retired：那台已不用，照常清理；separate：两台都还在用，这台换一份单独的备份 */
export type MacChoice = 'retired' | 'separate';

/** 恢复演练一回随机还原几个文件来对（后台的 BackupAPI.drillFiles） */
export const DRILL_FILES = 20;

/** 一回恢复演练：什么时候做完的、通过没有、还原了几个文件来对（备份里还没有能对的文件时是 0）、没通过时说为什么 */
export interface BackupDrill {
  at: Date;
  ok: boolean;
  files: number;
  message: string | null;
}

export const BACKUP_PHASES = ['snapshot', 'upload', 'prune', 'drill', 'password', 'restore', 'erase'] as const;

export interface BackupRunning {
  /** snapshot 正在给数据库拍快照；upload 正在传；prune 正在清过期的旧版本（每周一回，第 29 张）；drill 正在恢复演练（每月一回、或者点了，第 30 张）；password 正在换成新的备份密码（第 30 张）；restore 正在照「整理备份」里定的从备份取回来（备份整理第 05 张），取完接着备份一回；erase 正在把选了从备份删除、到了期限的删掉（第 06 张） */
  phase: (typeof BACKUP_PHASES)[number];
  /** 正在传到、正在清哪个目的地（拍快照时是 null） */
  destination: string | null;
  /** 这个目的地传到几成（0～1） */
  fraction: number;
  secondsLeft: number | null;
}

export const SCHEDULE_MODES = ['hours', 'daily', 'idle', 'manual'] as const;
/** 每隔几小时只能是这几个（后台的 BackupAPI.Schedule.everyHours） */
export const EVERY_HOURS = [1, 2, 3, 6, 12] as const;

/** 什么时候自动备份（后台的 BackupAPI.Schedule）：hours 每隔几小时、daily 每天几点（整点）、idle 电脑空闲时、manual 只手动 */
export interface BackupSchedule {
  mode: (typeof SCHEDULE_MODES)[number];
  hours: number;
  hour: number;
  onlyOnPower: boolean;
}

export interface Backup {
  password: boolean;
  destinations: BackupDestination[];
  running: BackupRunning | null;
  schedule: BackupSchedule;
  /** 下次大约什么时候自动备份（早于现在就是马上）；只手动的、没有连着的目的地时是 null */
  nextAt: Date | null;
  /** 这会儿用着电池 */
  onBattery: boolean;
  /** 整理备份那一行（备份整理第 04 张）：各有几条；旧后台不写是 null */
  tidy: TidyCounts | null;
}

/** 一份备份（历史版本）：restic 的短编号、什么时候备份的、那时候一共多少文件多大（读不出来是 null） */
export interface BackupVersion {
  id: string;
  time: Date;
  files: number | null;
  bytes: number | null;
}

/** 备份（WindowShell.backup）：现在怎样、设备份密码、叫外框弹面板选文件夹、添加外接硬盘或文件夹、测试连接和添加服务器或对象存储、移除、立即备份 */
export interface BackupApi {
  state(): Promise<Result<Backup>>;
  setPassword(password: string): Promise<Result<Backup>>;
  /** 改备份密码：旧密码不对、新的太短、和旧的一样回 failed 说为什么；成了在后面一个个目的地换（running 的 phase 是 password） */
  changePassword(old: string, next: string): Promise<Result<Backup>>;
  /** 点了取消是 null */
  pickFolder(): Promise<Result<string | null>>;
  addFolder(path: string, name: string): Promise<Result<Backup>>;
  /** 只看连不连得上、那里有没有备份，不建、不记 */
  test(fields: RemoteFields): Promise<Result<BackupTested>>;
  /** 先连一次，那里没有备份就建一份；成了才记下 */
  addRemote(fields: RemoteFields): Promise<Result<Backup>>;
  remove(id: string): Promise<Result<Backup>>;
  run(): Promise<Result<Backup>>;
  /** 改什么时候自动备份 */
  setSchedule(schedule: BackupSchedule): Promise<Result<Backup>>;
  /** 一个目的地里有哪几份，新的在前；外接硬盘没连上、服务器连不上回 failed 说为什么 */
  history(id: string): Promise<Result<BackupVersion[]>>;
  /** 恢复演练一个目的地：在后面做，马上回（running 的 phase 是 drill）；正在备份、正在演练、硬盘没连上回 failed 说为什么 */
  drill(id: string): Promise<Result<Backup>>;
  /** 另一台 Mac 还用不用（备份整理第 02 张）；merge：已不用时把它多存的并进这台（第 11 张） */
  macs(choice: MacChoice, merge?: boolean): Promise<Result<Backup>>;
  /** 另一台多存了哪几条（第 11 张）：要从备份里读它的数据库，外接硬盘没连、服务器连不上回 failed */
  macsExtra(): Promise<Result<MacExtra>>;
  /** 从备份还原（第 30 张） */
  restore: RestoreApi;
  /** 整理备份（备份整理第 04～07 张） */
  tidy: TidyApi;
}

/** 没写、写 null 都是 null；写了别的类型是 undefined（读不懂） */
const optional = <T,>(value: unknown, ok: (value: unknown) => value is T): T | null | undefined =>
  value === undefined || value === null ? null : ok(value) ? value : undefined;
const isText = (value: unknown): value is string => typeof value === 'string' && value.length > 0;

function parseDrill(raw: unknown): BackupDrill | null | undefined {
  if (raw === undefined || raw === null) return null;
  if (!isFields(raw) || typeof raw.ok !== 'boolean' || !isCount(raw.files)) return undefined;
  const at = parseTime(raw.at);
  const message = optional(raw.message, isText);
  if (!at || message === undefined) return undefined;
  return { at, ok: raw.ok, files: raw.files, message };
}

function parseDestination(raw: unknown): BackupDestination | null {
  if (!isFields(raw)) return null;
  const { id, kind, name, location, reachable } = raw;
  const known = DESTINATION_KINDS.find((one) => one === kind);
  if (!isText(id) || !known || !isText(name) || !isText(location) || typeof reachable !== 'boolean') return null;
  const lastAt = raw.last_at === undefined || raw.last_at === null ? null : (parseTime(raw.last_at) ?? undefined);
  const lastResult = optional(raw.last_result, (value): value is BackupResult => BACKUP_RESULTS.some((one) => one === value));
  const lastMessage = optional(raw.last_message, isText);
  const lastAdded = optional(raw.last_added, isCount);
  const lastFiles = optional(raw.last_files, isCount);
  const lastOkAt = raw.last_ok_at === undefined || raw.last_ok_at === null ? null : (parseTime(raw.last_ok_at) ?? undefined);
  const stale = raw.stale === undefined ? false : typeof raw.stale === 'boolean' ? raw.stale : undefined;
  if (lastAt === undefined || lastResult === undefined || lastMessage === undefined || lastAdded === undefined || lastFiles === undefined) return null;
  const drill = parseDrill(raw.drill);
  const oldPassword = raw.old_password === undefined ? false : typeof raw.old_password === 'boolean' ? raw.old_password : undefined;
  const other = parseOther(raw.other);
  if (lastOkAt === undefined || stale === undefined || drill === undefined || oldPassword === undefined || other === undefined) return null;
  return { id, kind: known, name, location, reachable, lastAt, lastResult, lastMessage, lastAdded, lastFiles, lastOkAt, stale, drill, oldPassword, other };
}

function parseOther(raw: unknown): BackupOther | null | undefined {
  if (raw === undefined || raw === null) return null;
  if (!isFields(raw) || !isText(raw.name)) return undefined;
  const at = parseTime(raw.at);
  return at ? { name: raw.name, at } : undefined;
}

/** 没送 schedule 的老后台当默认的每小时 */
export const STANDARD_SCHEDULE: BackupSchedule = { mode: 'hours', hours: 1, hour: 12, onlyOnPower: false };

function parseSchedule(raw: unknown): BackupSchedule | undefined {
  if (raw === undefined) return STANDARD_SCHEDULE;
  if (!isFields(raw)) return undefined;
  const mode = SCHEDULE_MODES.find((one) => one === raw.mode);
  const { hours, hour } = raw;
  if (!mode || !Number.isInteger(hours) || !Number.isInteger(hour) || typeof raw.only_on_power !== 'boolean') return undefined;
  return { mode, hours: hours as number, hour: hour as number, onlyOnPower: raw.only_on_power };
}

/** 往后台送的正文：四项都写 */
export const scheduleBody = (schedule: BackupSchedule) => ({ mode: schedule.mode, hours: schedule.hours, hour: schedule.hour, only_on_power: schedule.onlyOnPower });

export function parseHistory(body: unknown): BackupVersion[] | null {
  if (!isFields(body) || !Array.isArray(body.versions)) return null;
  const versions = body.versions.map((raw): BackupVersion | null => {
    if (!isFields(raw) || !isText(raw.id)) return null;
    const time = parseTime(raw.time);
    const files = optional(raw.files, isCount);
    const bytes = optional(raw.bytes, isCount);
    if (!time || files === undefined || bytes === undefined) return null;
    return { id: raw.id, time, files, bytes };
  });
  return versions.some((one) => one === null) ? null : (versions as BackupVersion[]);
}

export function parseTested(body: unknown): BackupTested | null {
  if (!isFields(body) || typeof body.ok !== 'boolean' || !isText(body.message)) return null;
  const field = optional(body.field, isText);
  return field === undefined ? null : { ok: body.ok, message: body.message, field };
}

/** 往后台送的正文：只送这一种要的几项（后台多一项都不收），名字没填不送 */
export function remoteBody(fields: RemoteFields): Record<string, string> {
  const pick = (names: string[]) => Object.fromEntries(names.map((name) => [name, (fields as unknown as Record<string, string>)[name] ?? '']));
  const body =
    fields.kind === 'sftp'
      ? pick(['kind', 'host', 'port', 'user', 'login', 'folder', ...(fields.login === 'password' ? ['password'] : [])])
      : pick(['kind', 'provider', 'region', 'bucket', 'folder', 'key_id', 'secret', ...(fields.provider === 'other' ? ['endpoint'] : [])]);
  if (fields.name.trim()) body.name = fields.name;
  return body;
}

function parseRunning(raw: unknown): BackupRunning | null | undefined {
  if (raw === undefined || raw === null) return null;
  const phase = BACKUP_PHASES.find((one) => one === (isFields(raw) ? raw.phase : undefined));
  if (!isFields(raw) || !phase) return undefined;
  const destination = optional(raw.destination, isText);
  const fraction = typeof raw.fraction === 'number' && raw.fraction >= 0 && raw.fraction <= 1 ? raw.fraction : undefined;
  const secondsLeft = optional(raw.seconds_left, isCount);
  if (destination === undefined || fraction === undefined || secondsLeft === undefined) return undefined;
  return { phase, destination, fraction, secondsLeft };
}

export function parseBackup(body: unknown): Backup | null {
  if (!isFields(body) || typeof body.password !== 'boolean' || !Array.isArray(body.destinations)) return null;
  const destinations = body.destinations.map(parseDestination);
  const running = parseRunning(body.running);
  const schedule = parseSchedule(body.schedule);
  const nextAt = body.next_at === undefined || body.next_at === null ? null : (parseTime(body.next_at) ?? undefined);
  const onBattery = body.on_battery === undefined ? false : typeof body.on_battery === 'boolean' ? body.on_battery : undefined;
  const tidy = body.tidy === undefined || body.tidy === null ? null : (parseTidyCounts(body.tidy) ?? undefined);
  if (destinations.some((one) => one === null) || running === undefined || !schedule || nextAt === undefined || onBattery === undefined) return null;
  if (tidy === undefined) return null;
  return { password: body.password, destinations: destinations as BackupDestination[], running, schedule, nextAt, onBattery, tidy };
}

/** 外框回的选好的文件夹：{path: "/…"}，点了取消是 {path: null} */
export function parsePicked(body: unknown): { path: string | null } | null {
  if (!isFields(body)) return null;
  if (body.path === null) return { path: null };
  return typeof body.path === 'string' && body.path.startsWith('/') ? { path: body.path } : null;
}
