// 把已有的 GitHub 项目重新整理一遍用的路和回话的格式（GitHub这条线第 16 张），照后台的 app/Sources/Shared/ProjectReworkAPI.swift 写；
// 样例在 app/Tests/Samples/WindowMessages.json。先整理 20 个样本给用户看，说「替换」才换上、接着整理剩下的。
import type { ImportWire } from './importProtocol';
import { parseProjectIntro, type ProjectIntro } from './projectIntro';
import { isCount, isFields, parseTime } from './protocol';
import type { Result } from './shell';

export const REWORK_PATH = '/v1/github/rework';
export const REWORK_SAMPLES_PATH = '/v1/github/rework/samples';
export const REWORK_PATHS = [REWORK_PATH, REWORK_SAMPLES_PATH];

/** 先整理几个给用户看（后台的 firstSamples） */
export const REWORK_SAMPLES = 20;

/** all 介绍重写一遍、标签重挑；tags 介绍不动，只重挑用途标签 */
const MODES = ['all', 'tags'] as const;
export type ReworkMode = (typeof MODES)[number];
/** sampling 在整理样本，sampled 样本好了等用户看，running 在整理剩下的，paused 停着，done 整理完了 */
const PHASES = ['sampling', 'sampled', 'running', 'paused', 'done'] as const;
export type ReworkPhase = (typeof PHASES)[number];

export interface ReworkFailed {
  id: number;
  name: string;
  problem: string;
}

export interface ReworkRun {
  mode: ReworkMode;
  phase: ReworkPhase;
  total: number;
  /** 这一段（样本，或者全部）要整理几个、完了几个 */
  target: number;
  done: number;
  /** 停着是因为出了毛病：为什么；用户自己暂停的是 null */
  problem: string | null;
  /** 自己会好的：在等什么、等到几点 */
  held: string | null;
  until: Date | null;
  /** 没整理成的，还是原来的样子 */
  failed: ReworkFailed[];
}

export interface ProjectRework {
  /** 两种各能整理几个；手上有一趟没整理完时是空的 */
  plans: { mode: ReworkMode; count: number }[];
  run: ReworkRun | null;
}

export interface ReworkSample {
  id: number;
  name: string;
  intro: ProjectIntro;
  /** 换上以后的样子：用户自己改过的几样已经照现在的放好 */
  fresh: ProjectIntro;
}

/** proceed 暂停着的接着来，看完样本的换上、整理剩下的；finish 收起来：样本还没换上的就是不要了；retry 没整理成的再来，写了 id 的只来那一个 */
export type ReworkAct = { action: 'start'; mode: ReworkMode } | { action: 'proceed' | 'pause' | 'finish' } | { action: 'retry'; id?: number };

export interface ProjectReworkApi {
  read(): Promise<Result<ProjectRework>>;
  act(act: ReworkAct): Promise<Result<ProjectRework>>;
  samples(): Promise<Result<ReworkSample[]>>;
}

export function reworkApi({ get, send }: Pick<ImportWire, 'get' | 'send'>): ProjectReworkApi {
  return {
    read: () => get(REWORK_PATH, [], parseRework, '重新整理项目'),
    act: (act) => send('POST', REWORK_PATH, act, parseRework, '重新整理项目'),
    samples: () => get(REWORK_SAMPLES_PATH, [], parseSamples, '重新整理的样本'),
  };
}

const text = (value: unknown) => (typeof value === 'string' && value ? value : null);
const oneOf = <T extends string>(all: readonly T[], value: unknown): T | null => all.find((one) => one === value) ?? null;

/** 一组里有一个读不懂，整组不认 */
function each<T>(value: unknown, read: (one: unknown) => T | null): T[] | null {
  if (!Array.isArray(value)) return null;
  const all = value.map(read);
  return all.some((one) => one === null) ? null : (all as T[]);
}

const parsePlan = (raw: unknown) => {
  const mode = isFields(raw) ? oneOf(MODES, raw.mode) : null;
  return mode && isFields(raw) && isCount(raw.count) ? { mode, count: raw.count } : null;
};

const parseFailed = (raw: unknown): ReworkFailed | null =>
  isFields(raw) && isCount(raw.id) && typeof raw.name === 'string' && typeof raw.problem === 'string'
    ? { id: raw.id, name: raw.name, problem: raw.problem }
    : null;

function parseRun(raw: unknown): ReworkRun | null {
  if (!isFields(raw)) return null;
  const mode = oneOf(MODES, raw.mode), phase = oneOf(PHASES, raw.phase), failed = each(raw.failed, parseFailed), { total, target, done } = raw;
  if (!mode || !phase || !failed || !isCount(total) || !isCount(target) || !isCount(done)) return null;
  return { mode, phase, total, target, done, problem: text(raw.problem), held: text(raw.held), until: parseTime(raw.until) ?? null, failed };
}

export function parseRework(body: unknown): ProjectRework | null {
  if (!isFields(body)) return null;
  const plans = each(body.plans, parsePlan), run = body.run === undefined ? null : parseRun(body.run);
  return plans && (run || body.run === undefined) ? { plans, run } : null;
}

const parseSample = (raw: unknown): ReworkSample | null => {
  if (!isFields(raw) || !isCount(raw.id) || typeof raw.name !== 'string') return null;
  const intro = parseProjectIntro(raw.intro), fresh = parseProjectIntro(raw.fresh);
  return intro && fresh ? { id: raw.id, name: raw.name, intro, fresh } : null;
};

export const parseSamples = (body: unknown): ReworkSample[] | null => (isFields(body) ? each(body.samples, parseSample) : null);
