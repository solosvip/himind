// 评论区怎么分（第 1 段第 10 张工单，规格用户故事 33～34）：一条最外层的评论连它下面回它的算一段对话，一段里按先后排成一串。
// 有作者本人说话的那几段（作者补充、作者回别人的问题）默认展开，回答连着问题一起看；只有别人的那几段默认收起。
import type { Comment, Post } from '../../bridge';

export interface ReplyLine {
  post: Post;
  byAuthor: boolean;
  /** 下面还接着这一段里的下一条（画连线） */
  continues: boolean;
}

export interface Conversation {
  /** 有作者本人说话的那几段，展开着 */
  author: ReplyLine[][];
  /** 只有别人的那几段，收起 */
  others: ReplyLine[][];
  /** 一共几条（连回复） */
  total: number;
  /** 收起的有几条 */
  othersCount: number;
}

export function conversation(comments: readonly Comment[]): Conversation {
  const author: ReplyLine[][] = [];
  const others: ReplyLine[][] = [];
  for (const comment of comments) {
    const lines = flatten(comment);
    (lines.some((line) => line.byAuthor) ? author : others).push(lines);
  }
  const count = (groups: ReplyLine[][]) => groups.reduce((sum, group) => sum + group.length, 0);
  return { author, others, total: count(author) + count(others), othersCount: count(others) };
}

function flatten(comment: Comment): ReplyLine[] {
  const out: ReplyLine[] = [];
  const walk = (one: Comment) => {
    out.push({ post: one.post, byAuthor: one.byAuthor, continues: false });
    one.replies.forEach(walk);
  };
  walk(comment);
  out.forEach((line, n) => (line.continues = n < out.length - 1));
  return out;
}

/** 拿掉删掉的那几条（第 11 张工单）：回删掉那条的挪到最外层，和后台一样（被回复的那条没了就放最外层）。后台回新的详情之前先这样画 */
export function withoutGone(comments: readonly Comment[], gone: ReadonlySet<string>): Comment[] {
  if (gone.size === 0) return [...comments];
  return comments.flatMap((one) => (gone.has(one.post.id) ? withoutGone(one.replies, gone) : [{ ...one, replies: withoutGone(one.replies, gone) }]));
}

/** 评论区里每一条（连回复）的编号；没有作者本人的那些（「仅保留作者本人」会删的）另列 */
export function commentIds(comments: readonly Comment[]): { all: string[]; others: string[] } {
  const all: string[] = [];
  const others: string[] = [];
  const walk = (one: Comment) => {
    all.push(one.post.id);
    if (!one.byAuthor) others.push(one.post.id);
    one.replies.forEach(walk);
  };
  comments.forEach(walk);
  return { all, others };
}

