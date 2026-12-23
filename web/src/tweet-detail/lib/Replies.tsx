// 评论区（照新原型 推特-详情.js 的 replies）：顶上一条「评论区 · 收到 N 条」，往下滚时停在工具栏下面；
// 有作者本人说话的那几段默认展开（作者的标「作者补充」），只有别人的收在「其他人的评论 · N 条」里，点一下用布局的弹簧展开、再点收起。
// 一段对话里回来回去的几条排成一串、头像之间连一条细线。
// 删评论（第 11 张工单，规格用户故事 34、36）：立即彻底删，「仅保留作者本人」、悬停的垃圾桶、⌘ 点或「⋯」里开始多选，
// 写在 commentDelete（Reddit 帖子的评论也用）；删掉一条，回它的挂到上一层（withoutGone）。
// 从按意思搜的结果点开、命中的图在「其他人的评论」里（搜索第 07 张）：一打开就展开，好滚到那张图。
import { useMemo, useState } from 'react';
import type { Comment, CommentPick } from '../../bridge';
import { Icon } from '../../icons';
import { countText, dateText } from '../../shared';
import { isFocused, useMediaFocus } from '../../tweet';
import { CommentsSection, DeleteOne, useCommentDelete } from './commentDelete';
import { conversation, withoutGone, type ReplyLine } from './conversation';
import { PostRow, SelfBadge } from './PostRow';

const replyRow = (id: string) => `.reply[data-post-id="${CSS.escape(id)}"]`;

export interface RepliesProps {
  comments: readonly Comment[];
  onOpen(url: string): void;
  /** 删几条或者只留作者本人的；回删成没有（没删成的原因外面已经说了） */
  onDelete(pick: CommentPick): Promise<boolean>;
}

export function Replies({ comments, onOpen, onDelete }: RepliesProps) {
  const del = useCommentDelete({ comments, onDelete, prune: withoutGone, row: replyRow });
  const { picking, picked, toggle, pickOnClick } = del;
  const talk = useMemo(() => conversation(del.shown), [del.shown]);
  const focus = useMediaFocus();
  const [open, setOpen] = useState(() => talk.others.some((lines) => lines.some((line) => line.post.media.some((one) => isFocused(focus, one)))));
  const now = new Date();

  const group = (lines: ReplyLine[], n: number) => (
    <div key={n} className="reply-group">
      {lines.map((line) => (
        <PostRow
          key={line.post.id}
          post={line.post}
          className="reply"
          note={line.post.publishedAt ? dateText(line.post.publishedAt, now) : ''}
          badge={line.byAuthor && <SelfBadge>作者补充</SelfBadge>}
          continues={line.continues}
          onOpen={onOpen}
          picked={picking ? picked.has(line.post.id) : undefined}
          onPick={picking ? () => toggle(line.post.id) : undefined}
          onClickCapture={pickOnClick(line.post.id)}
          action={!picking && <DeleteOne del={del} id={line.post.id} />}
        >
          {line.post.stats?.likes != null && (
            <div className="reply-like" aria-label={`喜欢 ${line.post.stats.likes}`}>
              <Icon name="like" size="md" />
              <span aria-hidden>{countText(line.post.stats.likes)}</span>
            </div>
          )}
        </PostRow>
      ))}
    </div>
  );
  return (
    <CommentsSection del={del} total={talk.total} keep="仅保留作者本人">
      {talk.author.map(group)}
      {talk.othersCount > 0 && (
        <>
          <button type="button" className="replies-toggle part-focus" aria-expanded={open} onClick={() => setOpen(!open)}>
            <span className="replies-toggle-ic" data-open={open ? '' : undefined}>
              <Icon name="chevronR" size="md" />
            </span>
            <span>{open ? '收起其他人的评论' : `其他人的评论 · ${talk.othersCount} 条`}</span>
          </button>
          <div className="replies-others" data-open={open ? '' : undefined} inert={!open}>
            <div>{talk.others.map(group)}</div>
          </div>
        </>
      )}
    </CommentsSection>
  );
}
