// 「拆」的请求（后台那边的路径在 app/Sources/Shared/KnowledgeAPI.swift 的 extracts）。开不了始的原因后台写在 error 里。
import type { Result } from '../shell';
import { accepted, grown, heard, jobs, plan, started, tried } from './extract';
import type { Grown, ExtractJob, ExtractPlan, ExtractStarted, ExtractTrial, ExtractTried } from './extract';

export const EXTRACT_PATH = '/v1/knowledge/extract';
export const EXTRACT_PLAN_PATH = '/v1/knowledge/extract/plan';
export const EXTRACT_CANCEL_PATH = '/v1/knowledge/extract/cancel';
export const EXTRACT_RETRY_PATH = '/v1/knowledge/extract/retry';
export const EXTRACT_HEARD_PATH = '/v1/knowledge/extract/heard';
export const EXTRACT_TRY_PATH = '/v1/knowledge/extract/try';
export const KNOWLEDGE_ITEM_PATH = '/v1/knowledge/item';

export interface ExtractApi {
  /** 照一个方向重新拆一条以前问：拆过哪几样、开不开得了始 */
  plan(key: string, direction: string): Promise<Result<ExtractPlan>>;
  /** 开始：一条收藏一件活 */
  start(keys: readonly string[], directions: readonly string[]): Promise<Result<ExtractStarted>>;
  /** 进度：没做完的全给，做完的给最近几十件，新的在前 */
  jobs(): Promise<Result<readonly ExtractJob[]>>;
  /** 这一条收藏（来源/平台编号）拆出了什么 */
  grown(key: string): Promise<Result<Grown>>;
  cancel(id: string): Promise<Result<true>>;
  retry(id: string): Promise<Result<true>>;
  /** 读不懂的那一回 AI 的原话 */
  heard(id: string, direction: string): Promise<Result<string>>;
  /** 拿一条收藏试跑，什么都不存：回一个号，再照号看拆成什么样 */
  attempt(trial: ExtractTrial): Promise<Result<string>>;
  attempted(id: string): Promise<Result<ExtractTried>>;
}

export function extractApi(shell: {
  get<T>(path: string, params: (string | null)[], parse: (body: unknown) => T | null, what: string): Promise<Result<T>>;
  send<T>(method: 'POST', path: string, body: unknown, parse: (body: unknown) => T | null, what: string): Promise<Result<T>>;
}): ExtractApi {
  const at = (name: string, value: string) => `${name}=${encodeURIComponent(value)}`;
  const done = (body: unknown) => (accepted(body) ? true : null);
  return {
    plan: (key, direction) => shell.send('POST', EXTRACT_PLAN_PATH, { keys: [key], only: direction }, (body) => plan(body) ?? null, '知识库'),
    start: (keys, directions) => shell.send('POST', EXTRACT_PATH, { keys, directions }, (body) => started(body) ?? null, '知识库'),
    jobs: () => shell.get(EXTRACT_PATH, [], (body) => jobs(body)?.jobs ?? null, '进度'),
    grown: (key) => shell.get(KNOWLEDGE_ITEM_PATH, [at('key', key)], (body) => grown(body) ?? null, '知识库'),
    cancel: (id) => shell.send('POST', EXTRACT_CANCEL_PATH, { id }, done, '停止'),
    retry: (id) => shell.send('POST', EXTRACT_RETRY_PATH, { id }, done, '重试'),
    heard: (id, direction) => shell.get(EXTRACT_HEARD_PATH, [at('id', id), at('direction', direction)], (body) => heard(body)?.text ?? null, 'AI 的回复'),
    attempt: (trial) => shell.send('POST', EXTRACT_TRY_PATH, trial, (body) => accepted(body)?.id ?? null, '试跑'),
    attempted: (id) => shell.get(EXTRACT_TRY_PATH, [at('id', id), 'wait=1'], (body) => tried(body) ?? null, '试跑'),
  };
}
