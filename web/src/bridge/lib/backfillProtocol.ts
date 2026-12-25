// 补下载、删掉已下载的用的路和回话的格式（媒体下载第 02 张），照后台的 app/Sources/Shared/BackfillAPI.swift 写；样例在 app/Tests/Samples/WindowMessages.json。
// 设置「资料库」的「下载媒体」那一组用：打开下载、勾上一样时问「要补多少」，补就叫后台慢慢下（同一网站隔 1～3 秒一个），网页隔一会儿问补到哪了；
// 关掉、去掉勾时先量「已经下好的占多少」，选了删掉就叫后台删、改回原网址；单独下载的另算，默认留着，勾了才一起删（下载与导出第 05 张）。
// 字段名在线上用下划线；有一处读不懂就整个算读不懂。shell.ts 把它要的两样（要一回、发一回）交过来。
import { isCount, isFields, parseTime } from './protocol';
import type { MediaChoice } from './settingsProtocol';
import type { Result } from './shell';

export const BACKFILL_PATH = '/v1/downloads/backfill';
export const BACKFILL_PLAN_PATH = '/v1/downloads/backfill/plan';
export const BACKFILL_START_PATH = '/v1/downloads/backfill/start';
export const BACKFILL_PAUSE_PATH = '/v1/downloads/backfill/pause';
export const LOCAL_MEDIA_PATH = '/v1/downloads/local';
export const LOCAL_MEDIA_REMOVE_PATH = '/v1/downloads/local/remove';
export const BACKFILL_PATHS = [BACKFILL_PATH, BACKFILL_PLAN_PATH, BACKFILL_START_PATH, BACKFILL_PAUSE_PATH, LOCAL_MEDIA_PATH, LOCAL_MEDIA_REMOVE_PATH];

export const BACKFILL_PHASES = ['idle', 'running', 'resting', 'paused'] as const;
export type BackfillPhase = (typeof BACKFILL_PHASES)[number];

/** 要补的有多少：图片几张（含没下的头像）、视频几个、约多大、按慢速约几秒补完 */
export interface BackfillPlan {
  images: number;
  videos: number;
  bytes: number;
  seconds: number;
}

export interface Backfill {
  /** 没在补、在下、在歇（每 1000 个歇一会儿，或者网连不上时歇一会儿再试）、暂停着 */
  phase: BackfillPhase;
  /** 这一轮补了几件、一共几件 */
  done: number;
  total: number;
  /** 按慢速约还要几秒 */
  seconds: number;
  /** 在歇的时候：什么时候接着；不在歇是 null */
  restUntil: Date | null;
  /** 勾着的那几样里还没下的（总开关关着是 0） */
  missing: BackfillPlan;
}

/** 已经下好的（删掉时：腾出了的）占多少、几个文件（缩略图一起算） */
export interface LocalMedia {
  bytes: number;
  files: number;
  /** 这几样里单独下载的（上面两个数不含它们）：几个、占多少；没有的、删完回的是 null */
  singles: { bytes: number; files: number } | null;
}

/** 补下载（WindowShell.backfill）：choice 是要动哪些来源的图片、哪些来源的视频（待定第 59 张） */
export interface BackfillApi {
  state(): Promise<Result<Backfill>>;
  plan(choice: MediaChoice): Promise<Result<BackfillPlan>>;
  /** 要补的里面有哔哩哔哩的视频、下载工具还没下过：reason 是 tools，用户答应了带 tools 再来一回（哔哩哔哩这条线第 06 张） */
  start(choice: MediaChoice, tools?: boolean): Promise<Result<Backfill>>;
  pause(paused: boolean): Promise<Result<Backfill>>;
  local(choice: MediaChoice): Promise<Result<LocalMedia>>;
  /** singles：单独下载的一起删（不写是留着） */
  remove(choice: MediaChoice, singles?: boolean): Promise<Result<LocalMedia>>;
}

export interface BackfillWire {
  get<T>(path: string, params: (string | null)[], parse: (body: unknown) => T | null, what: string): Promise<Result<T>>;
  send<T>(method: 'PUT' | 'POST', path: string, body: unknown, parse: (body: unknown) => T | null, what: string): Promise<Result<T>>;
}

/** 正文：照这个先后写（样例和外框的检查认得一模一样的字） */
const body = ({ images, videos }: MediaChoice) => ({ images, videos });

export function backfillApi({ get, send }: BackfillWire): BackfillApi {
  return {
    state: () => get(BACKFILL_PATH, [], parseBackfill, '补下载'),
    plan: (choice) => send('POST', BACKFILL_PLAN_PATH, body(choice), parseBackfillPlan, '补下载的数量'),
    start: (choice, tools = false) => send('POST', BACKFILL_START_PATH, { ...body(choice), ...(tools ? { tools } : {}) }, parseBackfill, '补下载'),
    pause: (paused) => send('POST', BACKFILL_PAUSE_PATH, { paused }, parseBackfill, '补下载'),
    local: (choice) => send('POST', LOCAL_MEDIA_PATH, body(choice), parseLocalMedia, '已下载的内容'),
    // 留着单独下载的不写 singles（后台不写就是留着），和样例一字不差
    remove: (choice, singles = false) => send('POST', LOCAL_MEDIA_REMOVE_PATH, { ...body(choice), ...(singles ? { singles } : {}) }, parseLocalMedia, '删除的结果'),
  };
}

export function parseBackfillPlan(body: unknown): BackfillPlan | null {
  if (!isFields(body)) return null;
  const { images, videos, bytes, seconds } = body;
  if (![images, videos, bytes, seconds].every(isCount)) return null;
  return { images: images as number, videos: videos as number, bytes: bytes as number, seconds: seconds as number };
}

export function parseBackfill(body: unknown): Backfill | null {
  if (!isFields(body)) return null;
  const phase = BACKFILL_PHASES.find((one) => one === body.phase);
  const { done, total, seconds } = body;
  const missing = parseBackfillPlan(body.missing);
  const restUntil = body.rest_until === undefined || body.rest_until === null ? null : (parseTime(body.rest_until) ?? undefined);
  if (!phase || ![done, total, seconds].every(isCount) || !missing || restUntil === undefined) return null;
  return { phase, done: done as number, total: total as number, seconds: seconds as number, restUntil, missing };
}

export function parseLocalMedia(body: unknown): LocalMedia | null {
  if (!isFields(body) || !isCount(body.bytes) || !isCount(body.files)) return null;
  if (body.singles === undefined || body.singles === null) return { bytes: body.bytes, files: body.files, singles: null };
  const singles = body.singles;
  if (!isFields(singles) || !isCount(singles.bytes) || !isCount(singles.files)) return null;
  return { bytes: body.bytes, files: body.files, singles: { bytes: singles.bytes, files: singles.files } };
}
