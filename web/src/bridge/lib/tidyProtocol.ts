// 「整理备份」（备份整理第 04～07 张，规格 .scratch/备份整理/spec.md、docs/adr/0014）：照后台的 app/Sources/Shared/TidyAPI.swift 写；
// 样例在 app/Tests/Samples/WindowMessages.json 的 tidyList、tidyCounts 和 webToShell 里的 requestTidy、decideTidy、eraseTidy。
// 备份和本机哪里不一样：四类，一条收藏一行，用它的文件夹认（彻底删除的收藏没有编号了）。记的决定后台马上照做、在后面做，
// 和备份一次只做一样；硬盘没连上的等连上了接着做。有一处读不懂就整个算读不懂。
import type { Backup } from './backupProtocol';
import { isCount, isFields, parseTime } from './protocol';
import type { Result } from './shell';

export const TIDY_PATH = '/v1/backup/tidy';
export const TIDY_DECIDE_PATH = '/v1/backup/tidy/decide';
export const TIDY_ERASE_PATH = '/v1/backup/tidy/erase';

/** 仅在备份、本机异常、仅在本机、本机已更新（后台的 TidyAPI.Kind） */
export const TIDY_KINDS = ['only', 'broken', 'local', 'updated'] as const;
export type TidyKind = (typeof TIDY_KINDS)[number];

/** 恢复到本机、只留在备份、从备份删除（后台的 TidyAPI.Choice） */
export const TIDY_CHOICES = ['restore', 'keep', 'delete'] as const;
export type TidyChoice = (typeof TIDY_CHOICES)[number];

/** 选了从备份删除，过几天才真删：期间改主意就不删（后台的 TidyAPI.regret） */
export const TIDY_REGRET_DAYS = 7;

/** 一条收藏在一类里的一行 */
export interface TidyItem {
  kind: TidyKind;
  folder: string;
  /** 收藏的编号；彻底删除的没有 */
  id: number | null;
  source: string;
  title: string;
  /** 几张图、几个视频、几个文件（拖进「文件」的 PDF、MD） */
  images: number;
  videos: number;
  files: number;
  /** 整条收藏（已彻底删除） */
  whole: boolean;
  /** 多大；还没比出来的、仅在本机的是 null */
  bytes: number | null;
  /** 什么时候没的、存的、换的 */
  at: Date;
  /** 原网站也没有了：备份里是最后一份 */
  lost: boolean;
  /** 在哪几个备份位置里（编号）；空的是备份里也没有 */
  places: string[];
  choice: TidyChoice | null;
  /** 选了从备份删除的：什么时候删 */
  due: Date | null;
  /** 没做成的原因 */
  problem: string | null;
}

/** 备份页那一行（Backup.tidy）：各有几条收藏 */
export interface TidyCounts {
  /** 还没决定的：仅在备份、本机异常 */
  only: number;
  broken: number;
  /** 选了只留在备份的 */
  kept: number;
  /** 选了恢复、还没做到的；没做成的 */
  restoring: number;
  failed: number;
  /** 选了从备份删除、还没删的；里面最早的什么时候删 */
  deleting: number;
  due: Date | null;
  /** 从备份恢复停下的原因（没连上、本机空间不足），过一会儿自己接着做 */
  message: string | null;
  /** 从备份删除没删成的原因（备份没成、此位置不允许删除），过一会儿再来；和 message 分开，窗口里两件事各写各的 */
  eraseMessage: string | null;
}

/** 记一条决定；choice 是 null：改回没决定 */
export interface TidyDecision {
  kind: TidyKind;
  folder: string;
  choice: TidyChoice | null;
}

/** 整理备份（WindowShell.backup.tidy）：列一类；记决定、立即删除回整个备份的样子（里面的 tidy 是各有几条） */
export interface TidyApi {
  list(kind: TidyKind): Promise<Result<TidyItem[]>>;
  decide(decisions: readonly TidyDecision[]): Promise<Result<Backup>>;
  /** 选了从备份删除的这几条不等期限，马上删 */
  erase(folders: readonly string[]): Promise<Result<Backup>>;
}

const isText = (value: unknown): value is string => typeof value === 'string' && value.length > 0;
const pick = <T extends string>(list: readonly T[], value: unknown): T | undefined => list.find((one) => one === value);

/** 没写是 null；写了读不懂是 undefined */
function optional<T>(value: unknown, parse: (value: unknown) => T | null | undefined): T | null | undefined {
  return value === undefined || value === null ? null : (parse(value) ?? undefined);
}

function parseItem(raw: unknown): TidyItem | null {
  if (!isFields(raw)) return null;
  const kind = pick(TIDY_KINDS, raw.kind);
  const at = parseTime(raw.at);
  const id = optional(raw.id, (value) => (isCount(value) ? value : null));
  const bytes = optional(raw.bytes, (value) => (isCount(value) ? value : null));
  const choice = optional(raw.choice, (value) => pick(TIDY_CHOICES, value));
  const due = optional(raw.due, parseTime);
  const problem = optional(raw.problem, (value) => (isText(value) ? value : null));
  const { folder, source, title, images, videos, files, whole, lost, places } = raw;
  if (!kind || !at || !isText(folder) || typeof source !== 'string' || typeof title !== 'string') return null;
  if (!isCount(images) || !isCount(videos) || !isCount(files) || typeof whole !== 'boolean' || typeof lost !== 'boolean') return null;
  if (!Array.isArray(places) || !places.every(isText)) return null;
  if (id === undefined || bytes === undefined || choice === undefined || due === undefined || problem === undefined) return null;
  return { kind, folder, id, source, title, images, videos, files, whole, bytes, at, lost, places: places as string[], choice, due, problem };
}

/** 列一类：{items: [...]}，后没的在前 */
export function parseTidyList(body: unknown): TidyItem[] | null {
  if (!isFields(body) || !Array.isArray(body.items)) return null;
  const items = body.items.map(parseItem);
  return items.every((one) => one !== null) ? (items as TidyItem[]) : null;
}

export function parseTidyCounts(raw: unknown): TidyCounts | null {
  if (!isFields(raw)) return null;
  const { only, broken, kept, restoring, failed, deleting } = raw;
  const due = optional(raw.due, parseTime);
  const message = optional(raw.message, (value) => (isText(value) ? value : null));
  const eraseMessage = optional(raw.erase_message, (value) => (isText(value) ? value : null));
  if (![only, broken, kept, restoring, failed, deleting].every(isCount)) return null;
  if (due === undefined || message === undefined || eraseMessage === undefined) return null;
  return { only, broken, kept, restoring, failed, deleting, due, message, eraseMessage } as TidyCounts;
}

/** 列一类要带的 */
export const tidyQuery = (kind: TidyKind) => [`kind=${kind}`];
