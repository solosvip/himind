// 假外框照后台的样子回废纸篓那两条路（app/Sources/Agent/Window/TrashRoutes.swift、Library/ItemTrash.swift，第 15 张工单）：
// 归档 GitHub 项目、放进废纸篓、放回（回真的变了的那几条，后台还会说它们变了）；彻底删除几条或一个来源的整个废纸篓（只删在废纸篓里的）。
// 撤销编号、撤销那条路在 fakeUndo.ts，fakeShell 把它们接起来。
import { ARCHIVE_PATH, PURGE_PATH, TRASH_PATH } from '../trashProtocol';
import type { WireItem } from '../protocol';
import type { FakeReply } from './fakePages';

export interface TrashAnswer extends FakeReply {
  /** 改过以后的整张表、要说变了的那几条（只有改成了才有） */
  items?: WireItem[];
  changed?: number[];
  /** 彻底删掉了的 */
  purged?: number[];
}

const fail = (status: number, error: string): TrashAnswer => ({ status, body: { error } });
const isIds = (ids: unknown): ids is number[] => Array.isArray(ids) && ids.length > 0 && ids.length <= 3000 && ids.every((id) => Number.isInteger(id) && id > 0);

/** 这条路假外框认不认；认就回话 */
export function answerTrash(items: readonly WireItem[], method: string, path: string, body: string | undefined): TrashAnswer | null {
  if (path !== TRASH_PATH && path !== PURGE_PATH && path !== ARCHIVE_PATH) return null;
  if (method !== 'POST') return fail(405, `${path} 不收 ${method}`);
  let fields: Record<string, unknown>;
  try {
    const parsed: unknown = JSON.parse(body ?? '');
    if (typeof parsed !== 'object' || parsed === null || Array.isArray(parsed)) return fail(400, '正文不是合法的 JSON');
    fields = parsed as Record<string, unknown>;
  } catch {
    return fail(400, '正文不是合法的 JSON');
  }
  if (path === TRASH_PATH) {
    const { ids, trashed } = fields;
    if (!isIds(ids)) return fail(400, 'ids 要 1～3000 个收藏的编号');
    if (typeof trashed !== 'boolean') return fail(400, 'trashed 要写 true（放进废纸篓）或 false（放回）');
    const changed = [...new Set(ids)].filter((id) => items.some((item) => item.id === id && (item.trashed ?? false) !== trashed));
    const next = items.map((item) => (changed.includes(item.id) ? { ...item, trashed, archived: undefined } : item));
    return { status: 200, body: { changed }, items: next, changed };
  }
  if (path === ARCHIVE_PATH) {
    const { ids } = fields;
    if (!isIds(ids)) return fail(400, 'ids 要 1～3000 个收藏的编号');
    const changed = [...new Set(ids)].filter((id) => items.some((item) => item.id === id && item.source === 'github' && !item.archived));
    const next = items.map((item): WireItem => (changed.includes(item.id) ? { ...item, trashed: true, archived: 'user' } : item));
    return { status: 200, body: { changed }, items: next, changed };
  }
  const { ids, source } = fields;
  if ((ids === undefined) === (source === undefined)) return fail(400, 'ids、source 写一样');
  if (ids !== undefined && !isIds(ids)) return fail(400, 'ids 要 1～3000 个收藏的编号');
  if (source !== undefined && (typeof source !== 'string' || !source)) return fail(400, 'source 要来源的编号');
  const picked = (item: WireItem) =>
    item.trashed === true && (ids === undefined ? item.source === source && !item.archived : (ids as number[]).includes(item.id));
  const purged = items.filter(picked).map((item) => item.id);
  return { status: 200, body: { purged }, items: items.filter((item) => !picked(item)), changed: purged, purged };
}
