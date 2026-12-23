// Reddit 帖子的评论（Reddit这条线第 02 张）：一层层挂着的回复数一共几条，删掉几条以后剩下的怎么挂。
// 后台删一条只拿掉它自己（app/Sources/Agent/Collect/RedditAdapter.swift 的 removing）：回它的那几条挂不回去，照页面先后当最外层，
// 排在它所在的那一整串后面、下一条最外层的评论前面；回它们的照旧挂在它们下面。窗口里删完先照这样画，后台回新的一份时不跳。
import type { Comment } from '../../bridge';

/** 连回复一共几条（页面上没展开、没存下的不算） */
export function countComments(comments: readonly Comment[]): number {
  return comments.reduce((n, one) => n + 1 + countComments(one.replies), 0);
}

/** 删掉 gone 里那几条以后剩下的：回删掉那条的挪到最外层（见文件开头） */
export function pruneReddit(comments: readonly Comment[], gone: ReadonlySet<string>): Comment[] {
  if (gone.size === 0) return [...comments];
  const out: Comment[] = [];
  // 留下这一条，下面删掉的那几条挪出去的（照页面先后）记进 orphans
  const keep = (one: Comment, orphans: Comment[]): Comment => ({
    ...one,
    replies: one.replies.flatMap((reply) => {
      if (!gone.has(reply.post.id)) return [keep(reply, orphans)];
      lift(reply, orphans);
      return [];
    }),
  });
  // 删掉的这一条：回它的挪出去；回它的也删了的，再往下一层挪
  const lift = (removed: Comment, orphans: Comment[]) => {
    for (const reply of removed.replies) {
      if (gone.has(reply.post.id)) {
        lift(reply, orphans);
        continue;
      }
      // 先占好位置：它下面又挪出来的排在它后面（页面上它在前）
      const at = orphans.length;
      orphans.push(reply);
      orphans[at] = keep(reply, orphans);
    }
  };
  for (const top of comments) {
    const orphans: Comment[] = [];
    if (gone.has(top.post.id)) lift(top, orphans);
    else out.push(keep(top, orphans));
    out.push(...orphans);
  }
  return out;
}
