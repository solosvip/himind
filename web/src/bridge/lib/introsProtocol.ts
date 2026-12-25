// AI 写 GitHub 项目的中文介绍用的路和回话的格式（GitHub这条线第 08 张），照后台的 app/Sources/Shared/ProjectIntroAPI.swift 写；
// 样例在 app/Tests/Samples/WindowMessages.json。写好的介绍跟着「存下了什么」（articleProtocol 的 project）来，这里只管写到哪了、补写、重试、单写一个。
import { isCount, isFields, parseTime } from './protocol';
import type { ImportWire } from './importProtocol';
import type { IntroPart, ProjectIntro } from './projectIntro';
import type { Result } from './shell';

export const INTROS_PATH = '/v1/github/intros';
export const INTROS_WRITE_PATH = '/v1/github/intros/write';
export const INTROS_EDIT_PATH = '/v1/github/intros/edit';
export const INTROS_DRAFT_PATH = '/v1/github/intros/draft';
export const INTROS_PATHS = [INTROS_PATH, INTROS_WRITE_PATH, INTROS_EDIT_PATH, INTROS_DRAFT_PATH];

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

/** 用户自己改的（第 13 张）：整份都带着，后台照原来的认出改了哪几样；release 是以前自己改过、不再留住的 */
export type IntroEdit = Pick<ProjectIntro, IntroPart> & { release?: IntroPart[] };

export interface ProjectIntrosApi {
  read(): Promise<Result<ProjectIntros>>;
  act(action: IntrosAction): Promise<Result<ProjectIntros>>;
  /** 给这一个写一份；有了的重新写，写好先存成草稿 */
  write(id: number): Promise<Result<ProjectIntros>>;
  /** 用户自己改介绍和标签 */
  edit(id: number, edit: IntroEdit): Promise<Result<true>>;
  /** 重写好的那一份：accept 换上，discard 不要 */
  decide(id: number, action: 'accept' | 'discard'): Promise<Result<true>>;
}

export function introsApi({ get, send }: Pick<ImportWire, 'get' | 'send'>): ProjectIntrosApi {
  return {
    read: () => get(INTROS_PATH, [], parseIntros, '项目介绍'),
    act: (action) => send('POST', INTROS_PATH, { action }, parseIntros, '项目介绍'),
    write: (id) => send('POST', INTROS_WRITE_PATH, { id }, parseIntros, '项目介绍'),
    edit: (id, { line, about, abilities, scenes, tags, tech, release }) =>
      send('POST', INTROS_EDIT_PATH, { id, line, about, abilities, scenes, tags, tech, ...(release?.length ? { release } : {}) }, done, '项目介绍'),
    decide: (id, action) => send('POST', INTROS_DRAFT_PATH, { id, action }, done, '项目介绍'),
  };
}

const done = (body: unknown) => (isFields(body) && body.ok === true ? true : null);

const text = (value: unknown) => (typeof value === 'string' && value ? value : null);

export function parseIntros(body: unknown): ProjectIntros | null {
  if (!isFields(body)) return null;
  const { missing, waiting, filling, failed } = body;
  if (!isCount(missing) || !isCount(waiting) || !isCount(filling) || !isCount(failed)) return null;
  return { missing, waiting, filling, failed, stopped: text(body.stopped), held: text(body.held), until: parseTime(body.until) ?? null };
}
