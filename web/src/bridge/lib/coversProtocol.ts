// 给一个 GitHub 项目换封面用的路和回话的格式（GitHub这条线第 09 张），照后台的 app/Sources/Shared/ProjectCoverAPI.swift 写；
// 样例在 app/Tests/Samples/WindowMessages.json。能换的有哪几张跟着「存下了什么」（articleProtocol 的 project）来，这里只管换。
import type { ImportWire } from './importProtocol';
import { isFields, parseTime } from './protocol';
import type { Result } from './shell';

export const COVERS_USE_PATH = '/v1/github/covers/use';
export const COVERS_ADD_PATH = '/v1/github/covers/add';
export const COVERS_PATHS = [COVERS_USE_PATH, COVERS_ADD_PATH];

/** original 项目原来的（都没有就是星图）；moved 从 HiGitHub 搬来的；own 用户自己选的 */
export const COVER_KINDS = ['original', 'moved', 'own'] as const;

export interface ProjectCoverChoice {
  /** 换的时候写它 */
  name: string;
  kind: (typeof COVER_KINDS)[number];
  /** 什么时候放进来的；原来的、搬来的是 null */
  at: Date | null;
  current: boolean;
  /** 小图的地址。原来的正用着时是 null（列表那一行里就有），没有图、画星图的也是 null */
  src: string | null;
}

export interface ProjectCoversApi {
  /** 换成哪一张；回换完以后的几张 */
  use(id: number, name: string): Promise<Result<ProjectCoverChoice[]>>;
  /** 弹出系统的面板选一张图；点了取消是 null */
  pick(): Promise<Result<string | null>>;
  /** 用这张图：留一份，换上 */
  add(id: number, path: string): Promise<Result<ProjectCoverChoice[]>>;
}

export function coversApi({ send, pick }: Pick<ImportWire, 'send' | 'pick'>): ProjectCoversApi {
  const parse = (body: unknown) => (isFields(body) ? parseCovers(body.covers) : null);
  return {
    use: (id, name) => send('POST', COVERS_USE_PATH, { id, name }, parse, '封面'),
    pick,
    add: (id, path) => send('POST', COVERS_ADD_PATH, { id, path }, parse, '封面'),
  };
}

/** 有一张读不懂整份不认：少一张、认错哪张在用，换起来都是错的 */
export function parseCovers(raw: unknown): ProjectCoverChoice[] | null {
  if (!Array.isArray(raw)) return null;
  const covers = raw.map((one): ProjectCoverChoice | null => {
    if (!isFields(one) || typeof one.name !== 'string' || !one.name || typeof one.current !== 'boolean') return null;
    const kind = COVER_KINDS.find((known) => known === one.kind);
    const at = one.at === undefined ? null : parseTime(one.at);
    const src = one.src === undefined ? null : one.src;
    if (!kind || (one.at !== undefined && !at) || (src !== null && (typeof src !== 'string' || !src))) return null;
    return { name: one.name, kind, at: at ?? null, current: one.current, src };
  });
  return covers.every((one) => one !== null) ? (covers as ProjectCoverChoice[]) : null;
}
