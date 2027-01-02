// 哔哩哔哩转发的动态的详情（哔哩哔哩这条线第 11 张，2026-12-24 用户选「转发的话和原动态一起存」）：先是转发的人写的那句，
// 下面一张细边圆角的卡片框着原动态——顶上小头像、名字、日期（点了在浏览器里打开它），下面是它的标题、字、图；
// 原动态是专栏的照原来的先后排（ColumnBody）；是视频、番剧、直播的，放它的封面和标题，点了在浏览器里打开；已经删了的写「原动态已不可访问」。
// 卡片的样子和推文详情里引用的那条一样（tweet-detail 的 QuoteCard）。下面照旧是收藏于哪天、存下的评论。
import { useRef, useState, type CSSProperties } from 'react';
import type { Item, Note, NoteCard, NoteImage, NoteOriginal, Shell } from '../../bridge';
import { Avatar, Picture } from '../../parts';
import { ItemInfo } from '../../item-info';
import { showPicture, usePictureTexts } from '../../picture-text';
import { dateText } from '../../shared';
import { saveName } from '../../viewer';
import { Carousel } from './Carousel';
import { ColumnBody } from './ColumnDetail';
import { NoteComments } from './NoteComments';
import { lostLabel, restoreAction, type NoteRestore } from './noteLost';
import { NoteAuthor, NoteMeta, NoteText, ownRatio } from './NoteParts';
import './forwardNote.css';

export interface ForwardNoteProps {
  item: Item;
  note: Note;
  original: NoteOriginal;
  shell: Shell;
  onAuthor?: () => void;
  restore: NoteRestore;
}

export function ForwardNote({ item, note, original, shell, onAuthor, restore }: ForwardNoteProps) {
  const box = useRef<HTMLElement>(null);
  const pictureText = usePictureTexts(shell, item.id, (one) => void showPicture(box.current, one));
  return (
    <article ref={box} className="note-detail note-forward" data-phase="ready">
      <NoteAuthor item={item} onAuthor={onAuthor} />
      {note.text && <NoteText text={note.text} />}
      <Pictures images={note.images} by={item.authorHandle} at={item.publishedAt} shell={shell} restore={restore} />
      <Origin original={original} shell={shell} restore={restore} />
      <NoteMeta item={item} />
      <ItemInfo pictureText={pictureText} />
      <NoteComments
        comments={note.comments}
        total={note.total}
        author={{ name: item.authorName, avatar: item.avatar, seed: item.authorHandle, mark: 'UP 主' }}
        shell={shell}
        restore={restore}
      />
    </article>
  );
}

function Origin({ original, shell, restore }: { original: NoteOriginal; shell: Shell; restore: NoteRestore }) {
  const { name, avatar, published, url, title, text, body, images, card } = original;
  if (original.gone) return <p className="note-origin note-origin-gone">原动态已不可访问</p>;
  const common = { images, by: name, at: published, shell, restore };
  return (
    <section className="note-origin" aria-label="原动态">
      <button type="button" className="note-origin-head part-focus" disabled={!url} title="在浏览器打开原动态" onClick={() => url && shell.openLink(url)}>
        <Avatar src={avatar} name={name} seed={name} size="xs" data-content="" />
        <span className="note-origin-name" data-content="">
          {name}
        </span>
        {published && <span className="note-origin-when">{dateText(published, new Date())}</span>}
      </button>
      {title && (
        <h2 className="note-origin-title" data-content="">
          {title}
        </h2>
      )}
      {body === null ? (
        <>
          {text && <NoteText text={text} />}
          <Pictures {...common} />
        </>
      ) : (
        <ColumnBody body={body} {...common} />
      )}
      {card && <Card card={card} shell={shell} restore={restore} />}
    </section>
  );
}

/** 一张张横着翻的图，框的高跟着眼下这张 */
function Pictures({ images, by, at, shell, restore }: { images: readonly NoteImage[]; by: string; at: Date | null; shell: Shell; restore: NoteRestore }) {
  const [shown, setShown] = useState(0);
  if (images.length === 0) return null;
  const names = images.map((_, k) => saveName(by, at, k + 1, images.length));
  const ratio = ownRatio(images[shown]);
  return (
    <div className="note-origin-media" style={{ '--r': ratio.toFixed(4) } as CSSProperties}>
      <Carousel images={images} ratio={ratio} follow onShow={setShown} names={names} tone="bili" shell={shell} restore={restore} />
    </div>
  );
}

/** 原动态里的那条视频、番剧、直播：左边封面（视频压着时长）、右边标题，整块点了在浏览器里打开 */
function Card({ card, shell, restore }: { card: NoteCard; shell: Shell; restore: NoteRestore }) {
  const { cover } = card;
  const action = cover && restoreAction(restore, { image: cover.file });
  return (
    <div className="note-origin-card">
      {cover && (
        <span className="note-origin-cover">
          <Picture src={cover.src} lostLabel={lostLabel('image', cover, action !== null, restore)} action={action} />
          {card.duration && <span className="note-origin-time">{card.duration}</span>}
        </span>
      )}
      <span className="note-origin-what" data-content="">
        {card.title}
      </span>
      <button type="button" className="note-origin-go part-focus" aria-label={`在浏览器打开：${card.title}`} title="在浏览器打开" onClick={() => shell.openLink(card.url)} />
    </div>
  );
}
