// 本地模型和本地处理（第 1 段第 34 张工单，新原型 设置.js 的「本地模型」「本地处理」两页）：
// 两个只在这台电脑上跑的模型（语义搜索、本地语音识别）下到哪一步了、开没开；本地处理的队列处理到哪、什么时候处理。
// 模型叫什么、有什么用、要下哪几样这些说明是界面上的字，网页自己写（settings 模块）；后台只说状态。
// 下载、处理的进度后台不推，设置页开着时隔一会儿再要一次（useRemote 的 every）。
// 后台的本地模型从搜索第 04 张接上（app/Sources/Shared/LocalModelAPI.swift，样例在 app/Tests/Samples/WindowMessages.json）：这一段只列语义搜索；
// 处理队列从搜索第 06 张接上（后台一直写 queue）；一条收藏「现在处理」也在这里（LOCAL_PROCESS_PATH）。
// 本地语音识别（视频转文字第 03 张）还没接，只有 ?sources=all 时检查里的假外框回。
import { isCount, isFields, parseTime } from './protocol';

export const LOCAL_PATH = '/v1/local';
export const LOCAL_MODEL_PATH = '/v1/local/model';
export const LOCAL_QUEUE_PATH = '/v1/local/queue';
export const LOCAL_PROCESS_PATH = '/v1/local/process';

export const MODEL_KEYS = ['semantic', 'asr', 'pictures'] as const;
export type ModelKey = (typeof MODEL_KEYS)[number];

/** 一个模型：none 没下、downloading 正在下（或正在装、正在试）、paused 停在半路、failed 没下成停着（error 说为什么）、ready 下完了（on 是开没开）；
 *  progress 是下了百分之几（0～100），part 是正在下第几样（从 0 数，照 settings 模块那份要下哪几样的顺序）；
 *  running 是模型这会儿在不在内存里（要用时才加载，闲 10 分钟自己卸掉），bytes 是下到这台电脑上的占多少（删掉能腾出这么多） */
export interface LocalModel {
  key: ModelKey;
  state: 'none' | 'downloading' | 'paused' | 'failed' | 'ready';
  progress: number;
  part: number;
  on: boolean;
  error: string | null;
  running: boolean;
  bytes: number;
  /** 干活时约占多少内存（字节；设置页照它写「算的时候约占 6 GB 内存」） */
  memory: number;
  /** 正在照新的版本单补装库（himind 升级以后头一回用到；state 是 downloading，设置页写「正在更新库」；本地模型统一管理第 02 张） */
  updating: boolean;
  /** 正在做的这一步自己下了多少（待定第 25 张）：done 下了多少字节、total 这一步约多大、speed 每秒多少（量得还不够久时是 null）；
   *  暂停、没下成、正在试的时候没有。设置页那一行照它写，整条进度条照旧按 progress */
  current?: StepProgress;
}

export interface StepProgress {
  done: number;
  total: number;
  speed: number | null;
}

export const QUEUE_MODES = ['night', 'now', 'idle'] as const;
export type QueueMode = (typeof QUEUE_MODES)[number];

/** 处理队列：做完几条、一共几条；什么时候处理（只在夜里的话从几点到几点）、只在插电时、慢速。
 *  running 是正在处理（新存的、不急的都算），finishing 是点了「暂停」、手上那条还没算完，awake 是这会儿拦着电脑睡眠（待定第 63 张）；
 *  perItem 是后台量出来的一条平均几秒（线上写 per_item；还没量过是 null，网页不写还要多久） */
export interface LocalQueue {
  done: number;
  total: number;
  running: boolean;
  finishing: boolean;
  awake: boolean;
  mode: QueueMode;
  from: string;
  to: string;
  plug: boolean;
  slow: boolean;
  perItem: number | null;
  /** 因为内存不够两个本地模型一起跑、排着在等谁做完（线上写 waiting_for：「转写」）；不用等时没有。点「现在开始」的回话里是「现在开始要等谁」 */
  waitingFor?: string;
  // 下面几样只有找接口的向量模型算时才有（待定第 303 张），别的时候不写
  /** 点了「暂停」：停到再点「立即开始」 */
  paused?: true;
  /** 一时没问通，写着在等什么（「网络连接失败，稍后自动继续」） */
  held?: string;
  /** 停住了，写着为什么（「余额不足」） */
  stopped?: string;
  /** 上面两样几点自己再来 */
  until?: Date;
}

/** 「现在处理」的回话：排上了几条；因为内存不够要等谁做完（弹提示条），不用等时没有 */
export interface LocalProcessed {
  queued: number;
  waitingFor?: string;
}

export interface Local {
  models: LocalModel[];
  /** 后台没写处理队列时是 null（搜索第 06 张以前的后台） */
  queue: LocalQueue | null;
  /** 语义搜索这会儿找谁算（待定第 303 张）：online 是接口的向量模型叫什么，本机那个不写；用不了的没有这一项（没选、本机那个没下好） */
  meaning?: { online?: string };
}

/** 对一个模型做的事 */
export type ModelAction = 'download' | 'pause' | 'resume' | 'on' | 'off' | 'delete';
/** 改队列：开始、暂停，或者改什么时候处理；不写的不改 */
export type QueueChange = Partial<Pick<LocalQueue, 'running' | 'mode' | 'from' | 'to' | 'plug' | 'slow'>>;

const isClock = (v: unknown): v is string => typeof v === 'string' && /^\d{2}:\d{2}$/.test(v);
const STATES = ['none', 'downloading', 'paused', 'failed', 'ready'] as const;

function parseModel(raw: unknown): LocalModel | null {
  if (!isFields(raw)) return null;
  const key = MODEL_KEYS.find((one) => one === raw.key);
  const state = STATES.find((one) => one === raw.state);
  if (!key || !state || !isCount(raw.progress) || raw.progress > 100 || !isCount(raw.part) || typeof raw.on !== 'boolean') return null;
  if (typeof raw.running !== 'boolean' || !isCount(raw.bytes) || !isCount(raw.memory) || (raw.error != null && typeof raw.error !== 'string')) return null;
  if (typeof raw.updating !== 'boolean') return null;
  const current = raw.current === undefined ? undefined : parseStep(raw.current);
  if (current === null) return null;
  return { key, state, progress: raw.progress, part: raw.part, on: raw.on, error: raw.error ?? null, running: raw.running, bytes: raw.bytes, memory: raw.memory,
    updating: raw.updating, ...(current ? { current } : {}) };
}

function parseStep(raw: unknown): StepProgress | null {
  if (!isFields(raw) || !isCount(raw.done) || !isCount(raw.total) || raw.done > raw.total) return null;
  if (raw.speed != null && !isCount(raw.speed)) return null;
  return { done: raw.done, total: raw.total, speed: raw.speed ?? null };
}

function parseQueue(q: unknown): LocalQueue | null {
  if (!isFields(q)) return null;
  const mode = QUEUE_MODES.find((one) => one === q.mode);
  if (!mode || !isCount(q.done) || !isCount(q.total) || q.done > q.total) return null;
  if (typeof q.running !== 'boolean' || typeof q.finishing !== 'boolean' || typeof q.awake !== 'boolean') return null;
  if (!isClock(q.from) || !isClock(q.to) || typeof q.plug !== 'boolean' || typeof q.slow !== 'boolean') return null;
  // 后台的字段名一律是下划线的（WindowAPI.encoder 照 perItem 写成 per_item）
  if (q.per_item != null && !(typeof q.per_item === 'number' && Number.isFinite(q.per_item) && q.per_item >= 0)) return null;
  const waiting = waitingFor(q);
  const online = parseOnline(q);
  if (!waiting || !online) return null;
  return {
    done: q.done, total: q.total, running: q.running, finishing: q.finishing, awake: q.awake,
    mode, from: q.from, to: q.to, plug: q.plug, slow: q.slow,
    perItem: q.per_item ?? null, ...waiting, ...online,
  };
}

/** 找接口算的那几样：没写的没有，写错了是 null */
function parseOnline({ paused, held, stopped, until }: Record<string, unknown>): Pick<LocalQueue, 'paused' | 'held' | 'stopped' | 'until'> | null {
  const texts = [held, stopped].every((one) => one === undefined || (typeof one === 'string' && one !== ''));
  const at = until === undefined ? undefined : parseTime(until);
  if (!texts || at === null || (paused !== undefined && typeof paused !== 'boolean')) return null;
  return {
    ...(paused && { paused }),
    ...(held ? { held: held as string } : {}),
    ...(stopped ? { stopped: stopped as string } : {}),
    ...(at && { until: at }),
  };
}

/** 后台写的 waiting_for（在等谁做完）：没写是 {}，写错了是 null */
function waitingFor(raw: Record<string, unknown>): { waitingFor?: string } | null {
  if (raw.waiting_for == null) return {};
  return typeof raw.waiting_for === 'string' && raw.waiting_for !== '' ? { waitingFor: raw.waiting_for } : null;
}

export function parseProcessed(body: unknown): LocalProcessed | null {
  if (!isFields(body) || !isCount(body.queued)) return null;
  const waiting = waitingFor(body);
  return waiting && { queued: body.queued, ...waiting };
}

export function parseLocal(body: unknown): Local | null {
  if (!isFields(body) || !Array.isArray(body.models)) return null;
  const models = body.models.map(parseModel);
  const queue = body.queue === undefined ? null : parseQueue(body.queue);
  const { meaning } = body;
  if (models.some((one) => one === null) || (body.queue !== undefined && !queue)) return null;
  if (meaning === undefined) return { models: models as LocalModel[], queue };
  if (!isFields(meaning) || !(meaning.online === undefined || (typeof meaning.online === 'string' && meaning.online !== ''))) return null;
  return { models: models as LocalModel[], queue, meaning: meaning.online === undefined ? {} : { online: meaning.online } };
}
