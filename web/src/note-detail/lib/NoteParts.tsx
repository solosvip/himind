// 图文详情里几种排法（NoteDetail 的图上字下、ForwardNote 的转发的动态）共用的几小块：作者那一行、正文里的话题、收藏于哪天 · 点赞数。
import type { ReactNode } from 'react';
import type { Item } from '../../bridge';
import { Icon } from '../../icons';
import { Avatar } from '../../parts';
import { countText, dateText } from '../../shared';

/** 作者那一行：头像、名字点了都去作者页 */
export function NoteAuthor({ item, onAuthor }: { item: Item; onAuthor?: () => void }) {
  return (
    <div className="note-author" data-author-head="">
      <button type="button" className="note-av part-focus" disabled={!onAuthor} onClick={onAuthor} aria-label={`前往 ${item.authorName} 的作者页`}>
        <Avatar src={item.avatar} name={item.authorName} seed={item.authorHandle} size="md" data-content="" />
      </button>
      <button type="button" className="note-name part-focus" disabled={!onAuthor} onClick={onAuthor} data-content="">
        {item.authorName}
      </button>
    </div>
  );
}

/** 正文，里面的 #话题 淡一档 */
export function NoteText({ text }: { text: string }) {
  return (
    <div className="note-text" data-content="">
      {topics(text)}
    </div>
  );
}

function topics(text: string): ReactNode[] {
  return text.split(/(#[^\s#]+)/g).map((part, k) => (part.startsWith('#') ? <span key={k} className="note-topic">{part}</span> : part));
}

/** 收藏于哪天 · 点赞数：正文下面一行小字 */
export function NoteMeta({ item }: { item: Item }) {
  return (
    <div className="note-meta">
      <span>收藏于 {dateText(item.savedAt, new Date())}</span>
      {item.note?.likes != null && (
        <span className="note-likes">
          <Icon name="like" size="md" />
          {countText(item.note.likes)}
        </span>
      )}
    </div>
  );
}

/** 图那一块的比例就是眼下这张图自己的（待定第 182 张）：宽不变、高跟着每一张，不留灰边；不知道多大的当 3:4 */
export const ownRatio = (one: { width: number; height: number } | undefined) => (one && one.width > 0 && one.height > 0 ? one.width / one.height : 3 / 4);
