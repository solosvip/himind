// 复制路径给 AI（第 1 段第 17 张工单）：后台的 app/Sources/Shared/ContentPaths.swift。样例在 app/Tests/Samples/WindowMessages.json。
// 网页要几条的 内容.md 在哪，拼好字叫外框放进剪贴板（Outgoing 的 copy）。没有了的、文件不在的（只存了链接、还没补全）后台不给。
import { isFields } from './protocol';

export const PATHS_PATH = '/v1/items/paths';

/** 一条的 内容.md 在哪（完整路径） */
export interface ContentPath {
  id: number;
  path: string;
}

/** 按问的先后，重复的只给一次 */
export function parsePaths(body: unknown): ContentPath[] | null {
  if (!isFields(body) || !Array.isArray(body.paths)) return null;
  const paths = body.paths.flatMap((one): ContentPath[] =>
    isFields(one) && Number.isInteger(one.id) && typeof one.path === 'string' && one.path.startsWith('/') ? [{ id: one.id as number, path: one.path }] : [],
  );
  return paths.length === body.paths.length ? paths : null;
}
