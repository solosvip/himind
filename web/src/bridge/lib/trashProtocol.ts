// 废纸篓和撤销（第 1 段第 15 张工单）：后台的 app/Sources/Shared/TrashAPI.swift。样例在 app/Tests/Samples/WindowMessages.json。
// 能撤的操作（标记、放进移出分类、新建删除分类、放进废纸篓、放回）回话里多一个撤销编号（Undoable 的 undo），撤的时候拿它来撤；
// 撤过了、太早记不住了，后台回 410（Result 的 gone）；撤的时候分类名字被占了回 409（failed，说为什么，这一步还能再撤）。
// 列表、时间轴默认不要废纸篓里的，要废纸篓里的是 PageQuery 的 trash；各来源废纸篓里几条在 tallies 里（markProtocol.ts）。
import { isFields, isInteger } from './protocol';

export const TRASH_PATH = '/v1/items/trash';
/** 几个 GitHub 项目归档（GitHub这条线第 14 张）；恢复和从废纸篓放回是同一条路（TRASH_PATH） */
export const ARCHIVE_PATH = '/v1/items/archive';
export const PURGE_PATH = '/v1/items/purge';
export const UNDO_PATH = '/v1/undo';

/** 能撤的操作回的：原来的回话，加后台记下的撤销编号（什么都没变的没有） */
export interface Undoable<T> {
  value: T;
  undo: number | null;
}

/** 撤了一步：变回去的那几条（已经彻底删掉的不在里面），分类有没有变（撤掉新建的、放回删掉的，要重新要一遍分类） */
export interface Undone {
  changed: number[];
  categories: boolean;
}

/** 彻底删除哪些：几条，或者一个来源的整个废纸篓 */
export type PurgePick = { ids: readonly number[] } | { source: string };

/** 读原来的回话，再读撤销编号；编号写错了整个算读不懂 */
export function undoable<T>(parse: (body: unknown) => T | null): (body: unknown) => Undoable<T> | null {
  return (body) => {
    const value = parse(body);
    if (value === null || !isFields(body)) return null;
    if (body.undo === undefined) return { value, undo: null };
    return isInteger(body.undo) && body.undo > 0 ? { value, undo: body.undo } : null;
  };
}

/** 彻底删除回的：真删掉的那几条 */
export function parsePurged(body: unknown): number[] | null {
  if (!isFields(body) || !Array.isArray(body.purged) || !body.purged.every(isInteger)) return null;
  return body.purged;
}

export function parseUndone(body: unknown): Undone | null {
  if (!isFields(body) || !Array.isArray(body.changed) || !body.changed.every(isInteger) || typeof body.categories !== 'boolean') return null;
  return { changed: body.changed, categories: body.categories };
}
