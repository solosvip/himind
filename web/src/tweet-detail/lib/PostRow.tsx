// 推文串里、评论里的一条（照新原型 推特-详情.js 的 thread-item、reply）：左边头像，右边一行名字、@账号 · 说明，下面内容。
// continues：这一串下面还接着一条，从头像下面画一条细线连到下一条的头像（线挂在这一条上，正文多长都刚好连上）。
// 评论（第 11 张工单）：onPick 给了就是在选要删的评论：这一条成了一个勾选框（Tab 能到、空格或回车选上），picked 是选上了（淡红底）；
// onClickCapture 先拿到点击（选着评论的时候点哪里都是选，不打开链接）；action 是名字那一行最右边的按钮（删除这条评论）。
// Reddit 的评论也用它（Reddit这条线第 02 张）：正文换成 Markdown（body），名字就是账号、不写「@账号」（bare）。
import type { KeyboardEvent, MouseEvent, ReactNode } from 'react';
import type { Post } from '../../bridge';
import { Avatar } from '../../parts';
import { PostBody } from './PostBody';

export interface PostRowProps {
  post: Post;
  className: string;
  /** @账号后面「·」接着写的（推文串第几条、评论的日期） */
  note: string;
  /** 名字那一行最后的小标（作者补充） */
  badge?: ReactNode;
  continues: boolean;
  onOpen(url: string): void;
  children?: ReactNode;
  picked?: boolean;
  onPick?(): void;
  onClickCapture?(event: MouseEvent<HTMLElement>): void;
  action?: ReactNode;
  /** 正文换成别的（Reddit 的评论是 Markdown，Reddit这条线第 02 张）；不给照推文画（PostBody） */
  body?: ReactNode;
  /** 名字就是账号（Reddit）：不再写「@账号」，名字后面直接「· 说明」 */
  bare?: boolean;
}

export function PostRow(props: PostRowProps) {
  const { post, className, note, badge, continues, onOpen, children, picked, onPick, onClickCapture, action, body, bare } = props;
  const pickKey = (event: KeyboardEvent<HTMLElement>) => {
    if (event.target !== event.currentTarget || (event.key !== ' ' && event.key !== 'Enter')) return;
    event.preventDefault();
    onPick?.();
  };
  const picking = onPick
    ? { role: 'checkbox', 'aria-checked': !!picked, 'aria-label': `${post.authorName}：${post.text.slice(0, 40)}`, tabIndex: 0, onKeyDown: pickKey }
    : {};
  return (
    <article
      className={`tw ${className}${onPick ? ' part-focus' : ''}`}
      data-continues={continues ? '' : undefined}
      data-post-id={post.id}
      data-picked={picked ? '' : undefined}
      onClickCapture={onClickCapture}
      {...picking}
    >
      <div className="tw-avatar">
        <Avatar src={post.avatar} name={post.authorName} seed={post.authorHandle} size="md" data-content="" />
      </div>
      <div className="tw-body">
        <div className="tw-head">
          <span className="tw-name" data-content="">
            {post.authorName}
          </span>
          <span className="tw-meta">
            {!bare && <span data-content="">@{post.authorHandle}</span>}
            {note && `${bare ? '' : ' '}· ${note}`}
          </span>
          {badge}
          {action && <span className="tw-action">{action}</span>}
        </div>
        {body ?? <PostBody post={post} onOpen={onOpen} />}
        {children}
      </div>
    </article>
  );
}

/** 名字那一行最后的小灰标：推文里作者本人的评论写「作者补充」，Reddit 楼主写的写「楼主」 */
export function SelfBadge({ children }: { children: ReactNode }) {
  return <span className="self-badge">{children}</span>;
}
