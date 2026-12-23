// 删评论（第 1 段第 11 张工单）：后台的 app/Sources/Shared/CommentAPI.swift。样例在 app/Tests/Samples/WindowMessages.json。
// 立即彻底删，不能撤销：评论从 内容.md 和原始数据里删掉，编号记进删除名单，插件重新抓取时跳过。只删评论，第一条和推文串删不了。
import { isFields } from './protocol';

export const DELETE_COMMENTS_PATH = '/v1/items/comments/delete';
/** 一次最多删几条（CommentAPI.maxComments）；「仅保留作者本人」不用一条条列 */
export const MAX_COMMENTS = 500;

/** 删哪几条：评论在平台上的编号（详情里每条评论的 post.id），或者只留作者本人的 */
export type CommentPick = { comments: readonly string[] } | { keep: 'author' };

/** 发给后台的正文（字段的顺序和样例一样） */
export function deleteBody(item: number, pick: CommentPick): { id: number; comments: string[] } | { id: number; keep: 'author' } {
  return 'keep' in pick ? { id: item, keep: pick.keep } : { id: item, comments: [...pick.comments] };
}

/** 真删掉的那几条，按编号先后 */
export function parseDeleted(body: unknown): string[] | null {
  if (!isFields(body) || !Array.isArray(body.deleted)) return null;
  const ids = body.deleted.filter((one): one is string => typeof one === 'string');
  return ids.length === body.deleted.length ? ids : null;
}
