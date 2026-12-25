// 收藏时存下的评论（小红书、抖音、Instagram、哔哩哔哩的动态和专栏）：像小红书——头像、灰色名字、正文，下面时间和点赞，作者自己回的标「作者」。
// 哔哩哔哩的（哔哩哔哩这条线第 09 张）还有：置顶的标「置顶」、评论里的图（点开看大图，右键一样能存、能单独下载）、
// 已经存下的回复缩在被回的那条下面、没存下来的写「另有 N 条回复未保存」；知道原网站上一共多少条的，标题右边写存了多少条。
import type { NoteComment, NoteImage, Shell } from '../../bridge';
import { Icon } from '../../icons';
import { addContextEntries, Avatar, Picture } from '../../parts';
import { countText } from '../../shared';
import { imageEntries, saveName, viewImages } from '../../viewer';
import { lostLabel, restoreAction, viewImage, type NoteRestore } from './noteLost';

export interface NoteCommentsProps {
  comments: readonly NoteComment[];
  /** 存的时候原网站上一共多少条；平台没给是 null */
  total: number | null;
  /** 作者自己回的：名字、头像用列表那一条的，名字后面标 mark（「作者」「UP 主」） */
  author: { name: string; avatar: string | null; seed: string; mark: string };
  shell: Shell;
  restore: NoteRestore;
}

const countAll = (list: readonly NoteComment[]): number => list.reduce((sum, one) => sum + 1 + countAll(one.replies), 0);
const number = (n: number) => n.toLocaleString('en-US');

export function NoteComments({ comments, total, author, shell, restore }: NoteCommentsProps) {
  if (comments.length === 0) return null;
  const saved = countAll(comments);
  const one = (comment: NoteComment, reply: boolean, key: number) => (
    <div key={key} className="note-cmt" data-reply={reply || undefined}>
      <Avatar
        src={comment.self ? author.avatar : comment.avatar}
        name={comment.self ? author.name : comment.name}
        seed={comment.self ? author.seed : comment.name}
        size={reply ? 'xs' : 'md'}
        data-content=""
      />
      <div className="note-cmt-body">
        <div className="note-cmt-name">
          <span data-content="">{comment.self ? author.name : comment.name}</span>
          {comment.self && <span className="note-self">{author.mark}</span>}
          {comment.pinned && <span className="note-pinned">置顶</span>}
        </div>
        {comment.text && (
          <div className="note-cmt-text" data-content="">
            {comment.text}
          </div>
        )}
        {comment.images.length > 0 && <Pictures images={comment.images} name={comment.name} shell={shell} restore={restore} />}
        <div className="note-cmt-meta">
          <span data-content="">{comment.time}</span>
          {comment.likes != null && (
            <span className="note-likes">
              <Icon name="like" size="md" />
              {countText(comment.likes)}
            </span>
          )}
        </div>
        {comment.replies.length > 0 && <div className="note-replies">{comment.replies.map((each, k) => one(each, true, k))}</div>}
        {comment.more > 0 && <p className="note-more">{`另有 ${number(comment.more)} 条回复未保存`}</p>}
      </div>
    </div>
  );
  return (
    // 评论不搜（待定第 44 张），从搜索结果点开时也不标黄
    <section className="note-cmts" data-no-hits="">
      <div className="note-cmts-top">
        <h2 className="note-cmts-h">{`共 ${number(total ?? saved)} 条评论`}</h2>
        {total !== null && <span className="note-cmts-kept">{`已保存 ${number(saved)} 条`}</span>}
      </div>
      {comments.map((comment, k) => one(comment, false, k))}
    </section>
  );
}

/** 一条评论里的几张图：一样大的方格，放不下就换行 */
function Pictures({ images, name, shell, restore }: { images: readonly NoteImage[]; name: string; shell: Shell; restore: NoteRestore }) {
  const list = () => images.map((one, k) => viewImage(one, saveName(name, null, k + 1, images.length, '评论'), restore));
  return (
    <div className="note-cmt-pics">
      {images.map((one, k) => {
        const action = restoreAction(restore, { image: one.file });
        return (
          <div key={k} className="note-cmt-pic">
            <Picture src={one.src} lostLabel={lostLabel('image', one, action !== null, restore.backup?.damaged)} action={action} />
            <button
              type="button"
              className="note-zoom part-focus"
              aria-label={images.length > 1 ? `查看大图（第 ${k + 1} 张）` : '查看大图'}
              onClick={(event) => viewImages(list(), k, event.currentTarget)}
              onContextMenu={(event) => addContextEntries(event, imageEntries(shell, { images: list(), index: k }, event.currentTarget))}
            />
          </div>
        );
      })}
    </div>
  );
}
