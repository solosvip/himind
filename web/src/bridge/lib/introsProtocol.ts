// AI 写 GitHub 项目的中文介绍用的路和回话的格式（GitHub这条线第 08 张），照后台的 app/Sources/Shared/ProjectIntroAPI.swift 写；
// 样例在 app/Tests/Samples/WindowMessages.json。写好的介绍跟着「存下了什么」（articleProtocol 的 project）来，这里只管写到哪了、补写、重试、单写一个。
import { isCount, isFields, parseTime } from './protocol';
import type { ImportWire } from './importProtocol';
import type { Result } from './shell';

export const INTROS_PATH = '/v1/github/intros';
export const INTROS_WRITE_PATH = '/v1/github/intros/write';
export const INTROS_PATHS = [INTROS_PATH, INTROS_WRITE_PATH];

export interface ProjectIntros {
  /** 还没有介绍、也没排上的 */
  missing: number;
  /** 排着的，其中补写以前存的有几个 */
  waiting: number;
  filling: number;
  /** 没写成的 */
  failed: number;
  /** 整队停住了，要用户去改：为什么 */
  stopped: string | null;
  /** 自己会好的：在等什么、等到几点 */
  held: string | null;
  until: Date | null;
}

/** fill 给还没有介绍的都写；stop 补写停下，新收的照旧写；retry 没写成的、停住的再来 */
export type IntrosAction = 'fill' | 'stop' | 'retry';

export interface ProjectIntrosApi {
  read(): Promise<Result<ProjectIntros>>;
  act(action: IntrosAction): Promise<Result<ProjectIntros>>;
  /** 给这一个写一份，有了的重新写 */
  write(id: number): Promise<Result<ProjectIntros>>;
}

export function introsApi({ get, send }: Pick<ImportWire, 'get' | 'send'>): ProjectIntrosApi {
  return {
    read: () => get(INTROS_PATH, [], parseIntros, '项目介绍'),
    act: (action) => send('POST', INTROS_PATH, { action }, parseIntros, '项目介绍'),
    write: (id) => send('POST', INTROS_WRITE_PATH, { id }, parseIntros, '项目介绍'),
  };
}

const text = (value: unknown) => (typeof value === 'string' && value ? value : null);

export function parseIntros(body: unknown): ProjectIntros | null {
  if (!isFields(body)) return null;
  const { missing, waiting, filling, failed } = body;
  if (!isCount(missing) || !isCount(waiting) || !isCount(filling) || !isCount(failed)) return null;
  return { missing, waiting, filling, failed, stopped: text(body.stopped), held: text(body.held), until: parseTime(body.until) ?? null };
}
