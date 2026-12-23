// 假外框照后台的样子删评论（app/Sources/Agent/Library/Library+Comments.swift，第 1 段第 11 张工单）：
// 删掉的记下来，之后回详情时拿掉；回删掉那条的挪到最外层（和后台一样，被回复的那条没了就放最外层）。只删评论，推文串、第一条删不了。
// Reddit 帖子照后台那样（app/Sources/Agent/Collect/RedditAdapter.swift 的 removing、RedditPost 的 tree）：评论按页面先后排成一串、记着回的是谁，
// 拿掉删的以后重新挂，回的那条没了的照它在这一串里的位置当最外层（排在它那一整串后面）。
import { DELETE_COMMENTS_PATH, MAX_COMMENTS } from '../commentProtocol';
import type { FakeReply } from './fakePages';

interface WireComment {
  post: { id: string };
  by_author: boolean;
  replies: WireComment[];
}

export interface FakeComments {
  /** 删评论那条路：回话，和这一条变了（后台推给窗口的）；不是这条路是 null */
  answer(method: string, path: string, body: string | undefined, detailOf: (id: number) => unknown): (FakeReply & { changed?: number[] }) | null;
  /** 回给窗口的详情里拿掉删掉的那几条 */
  prune(detail: unknown): unknown;
  /** 删掉过哪几条（检查看） */
  deleted: ReadonlySet<string>;
}

export function fakeComments(): FakeComments {
  const gone = new Set<string>();
  const keep = (list: WireComment[]): WireComment[] =>
    list.flatMap((one) => (gone.has(one.post.id) ? keep(one.replies) : [{ ...one, replies: keep(one.replies) }]));
  const everyone = (list: WireComment[]): WireComment[] => list.flatMap((one) => [one, ...everyone(one.replies)]);
  const keepReddit = (list: WireComment[]): WireComment[] => {
    const order: { one: WireComment; parent: string | null }[] = [];
    const walk = (rows: WireComment[], parent: string | null) =>
      rows.forEach((one) => {
        order.push({ one, parent });
        walk(one.replies, one.post.id);
      });
    walk(list, null);
    const top: WireComment[] = [];
    const built = new Map<string, WireComment>();
    for (const { one, parent } of order) {
      if (gone.has(one.post.id)) continue;
      const row = { ...one, replies: [] as WireComment[] };
      built.set(one.post.id, row);
      const above = parent === null ? undefined : built.get(parent);
      (above ? above.replies : top).push(row);
    }
    return top;
  };
  const reddit = (detail: unknown) => (detail as { source?: unknown }).source === 'reddit';
  const commentsOf = (detail: unknown) => ((detail as { comments?: WireComment[] } | null)?.comments ?? []);
  return {
    deleted: gone,
    prune(detail) {
      if (!detail || typeof detail !== 'object' || gone.size === 0) return detail;
      return { ...detail, comments: (reddit(detail) ? keepReddit : keep)(commentsOf(detail)) };
    },
    answer(method, path, body, detailOf) {
      if (path !== DELETE_COMMENTS_PATH) return null;
      if (method !== 'POST') return { status: 405, body: { error: `${path} 不收 ${method}` } };
      let ask: { id?: unknown; comments?: unknown; keep?: unknown };
      try {
        ask = JSON.parse(body ?? '');
      } catch {
        return { status: 400, body: { error: '要删的不是合法的 JSON' } };
      }
      if (typeof ask.id !== 'number') return { status: 400, body: { error: 'id 要写收藏的编号' } };
      const listed = Array.isArray(ask.comments) && ask.comments.length >= 1 && ask.comments.length <= MAX_COMMENTS && ask.comments.every((one) => typeof one === 'string');
      if (!(listed && ask.keep === undefined) && !(ask.keep === 'author' && ask.comments === undefined)) {
        return { status: 400, body: { error: 'comments、keep 要写一样' } };
      }
      const detail = detailOf(ask.id);
      if (!detail) return { status: 404, body: { error: '此收藏不存在，可能已被删除' } };
      const all = everyone((reddit(detail) ? keepReddit : keep)(commentsOf(detail)));
      const wanted = new Set(listed ? (ask.comments as string[]) : []);
      const chosen = all.filter((one) => (ask.keep === 'author' ? !one.by_author : wanted.has(one.post.id))).map((one) => one.post.id);
      chosen.forEach((id) => gone.add(id));
      return { status: 200, body: { deleted: chosen }, changed: chosen.length ? [ask.id] : [] };
    },
  };
}
