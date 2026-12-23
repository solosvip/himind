// 帖子的评论区（Reddit这条线第 02 张，照第 01 张的小样）：顶上「评论区 共 N 条」和推文的一样（往下滚时停在工具栏下面，删评论那几颗按钮）；
// 下面一层层往里缩，每一层从上一条的头像下面拉一条细竖线；每条是头像、名字 · 什么时候、楼主写的标「楼主」（推文「作者补充」那颗小标），
// 字是 Markdown（RedditMarkdown），外文的下面一行「翻译」，最下面赞数（Reddit 那个朝上的箭头）。页面上没展开的回复写一行「还有 N 条回复」。
// 删评论和推文的一套（tweet-detail 的 useCommentDelete：悬停垃圾桶、「仅保留楼主」、⌘ 点多选）；删一条只拿掉它自己，回它的照后台挪到最外层（pruneReddit）。
import type { Comment, CommentPick } from '../../bridge';
import { Icon } from '../../icons';
import type { MarkdownLinks } from '../../markdown';
import { countText, dateText } from '../../shared';
import { CommentsSection, DeleteOne, PostRow, SelfBadge, TranslateLine, useCommentDelete, useTranslating, type CommentDelete } from '../../tweet-detail';
import { RedditMarkdown } from './RedditMarkdown';
import { countComments, pruneReddit } from './redditTree';

/** 删的时候收起来的只是这一条自己那一行（回它的照留） */
const commentRow = (id: string) => `.rdc-row[data-post-id="${CSS.escape(id)}"]`;

export interface RedditCommentsProps {
  comments: readonly Comment[];
  links: MarkdownLinks;
  onOpen(url: string): void;
  onDelete(pick: CommentPick): Promise<boolean>;
}

export function RedditComments({ comments, links, onOpen, onDelete }: RedditCommentsProps) {
  const del = useCommentDelete({ comments, onDelete, prune: pruneReddit, row: commentRow });
  const now = new Date();
  return (
    <CommentsSection del={del} total={countComments(del.shown)} keep="仅保留楼主">
      <div className="rdc-list">
        {del.shown.map((one) => (
          <RedditComment key={one.post.id} comment={one} del={del} links={links} onOpen={onOpen} now={now} />
        ))}
      </div>
    </CommentsSection>
  );
}

interface CommentProps {
  comment: Comment;
  del: CommentDelete;
  links: MarkdownLinks;
  onOpen(url: string): void;
  now: Date;
}

function RedditComment({ comment, del, links, onOpen, now }: CommentProps) {
  const translating = useTranslating();
  const stored = comment.post;
  const post = translating ? translating.view(stored) : stored;
  const id = stored.id;
  const more = comment.more ?? 0;
  const kids = comment.replies.length > 0 || more > 0;
  const likes = stored.stats?.likes ?? null;
  return (
    <div className="rdc" data-kids={kids ? '' : undefined}>
      <PostRow
        post={post}
        className="reply rdc-row"
        note={stored.publishedAt ? dateText(stored.publishedAt, now) : ''}
        badge={comment.byAuthor && <SelfBadge>楼主</SelfBadge>}
        continues={false}
        onOpen={onOpen}
        bare
        picked={del.picking ? del.picked.has(id) : undefined}
        onPick={del.picking ? () => del.toggle(id) : undefined}
        onClickCapture={del.pickOnClick(id)}
        action={!del.picking && <DeleteOne del={del} id={id} />}
        body={
          <>
            <RedditMarkdown className="rdc-text" text={post.text} links={links} />
            <TranslateLine post={stored} />
          </>
        }
      >
        {likes !== null && (
          <div className="reply-like" aria-label={`赞 ${likes}`}>
            <Icon name="upvote" size="md" />
            <span aria-hidden>{countText(likes)}</span>
          </div>
        )}
      </PostRow>
      {kids && (
        <div className="rdc-kids">
          {comment.replies.map((one) => (
            <RedditComment key={one.post.id} comment={one} del={del} links={links} onOpen={onOpen} now={now} />
          ))}
          {more > 0 && <p className="rdc-more">还有 {more} 条回复，存的时候页面上没展开</p>}
        </div>
      )}
    </div>
  );
}
