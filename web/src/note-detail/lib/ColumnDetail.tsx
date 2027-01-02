// 哔哩哔哩专栏的详情（哔哩哔哩这条线第 07 张，2026-12-24 用户选「照原来的位置，夹在段落中间」）：像网页的正文那样往下读——
// 作者那一行、大标题（ReadingHead），正文照后台写好的 MD 排（MarkdownBody），图占着它自己的比例、窄图不拉大，点开看大图、一篇的图一起翻，
// 右键一样能存、能单独下载、能从备份恢复；下面是存下的评论（NoteComments）。
import { useMemo, useRef } from 'react';
import type { Item, Note, NoteImage, Shell } from '../../bridge';
import { ItemInfo } from '../../item-info';
import { MarkdownBody, parseMarkdown } from '../../markdown';
import { articleLinks } from '../../original-page';
import { addContextEntries, Picture } from '../../parts';
import { showPicture, usePictureTexts } from '../../picture-text';
import { ReadingHead, readingMinutes } from '../../reading';
import { dateText } from '../../shared';
import { imageEntries, saveName, viewImages } from '../../viewer';
import { NoteComments } from './NoteComments';
import { lostLabel, restoreAction, viewImage, type NoteRestore } from './noteLost';
import './columnDetail.css';

export interface ColumnDetailProps {
  item: Item;
  note: Note;
  body: string;
  shell: Shell;
  onAuthor?: () => void;
  restore: NoteRestore;
}

export function ColumnDetail({ item, note, body, shell, onAuthor, restore }: ColumnDetailProps) {
  const box = useRef<HTMLElement>(null);
  const pictureText = usePictureTexts(shell, item.id, (one) => void showPicture(box.current, one));
  return (
    <article ref={box} className="reading note-column" data-phase="ready">
      <ReadingHead
        author={{ avatar: item.avatar, name: item.authorName, seed: item.authorHandle }}
        onAuthor={onAuthor}
        facts={['专栏', `收藏于 ${dateText(item.savedAt, new Date())}`, note.text && `约 ${readingMinutes(note.text)} 分钟读完`].filter(Boolean)}
        title={item.note?.title ?? item.lead}
      />
      <ColumnBody body={body} images={note.images} by={item.authorHandle} at={item.publishedAt} shell={shell} restore={restore} />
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

export interface ColumnBodyProps {
  body: string;
  images: readonly NoteImage[];
  /** 谁在哪天发的：存图时的名字照它起 */
  by: string;
  at: Date | null;
  shell: Shell;
  restore: NoteRestore;
}

/** 照原来先后排的正文，图夹在段落中间：专栏自己和转发的动态里框着的专栏（ForwardNote）共用 */
export function ColumnBody({ body, images, by, at, shell, restore }: ColumnBodyProps) {
  const doc = useMemo(() => parseMarkdown(body), [body]);
  const links = useMemo(() => articleLinks(shell), [shell]);
  const list = () => images.map((one, k) => viewImage(one, saveName(by, at, k + 1, images.length), restore));
  const image = (src: string) => {
    const k = images.findIndex((one) => one.src === src);
    const one = images[k];
    if (!one) return null;
    return (
      <Figure
        one={one}
        label={images.length > 1 ? `查看大图（第 ${k + 1} 张）` : '查看大图'}
        restore={restore}
        onView={(from) => viewImages(list(), k, from)}
        onMenu={(event) => addContextEntries(event, imageEntries(shell, { images: list(), index: k }, event.currentTarget))}
      />
    );
  };
  return <MarkdownBody doc={doc} links={links} image={image} />;
}

interface FigureProps {
  one: NoteImage;
  label: string;
  restore: NoteRestore;
  onView(from: HTMLElement): void;
  onMenu(event: React.MouseEvent<HTMLElement>): void;
}

/** 正文里的一张图：没加载出来以前就占好它的大小，下面的字不跳 */
function Figure({ one, label, restore, onView, onMenu }: FigureProps) {
  const action = restoreAction(restore, { image: one.file });
  return (
    <span className="column-fig" style={{ width: `min(100%, ${one.width}px)`, aspectRatio: `${one.width} / ${one.height}` }}>
      <Picture src={one.src} lostLabel={lostLabel('image', one, action !== null, restore)} action={action} data-picture={one.file ?? undefined} />
      <button type="button" className="note-zoom part-focus" aria-label={label} onClick={(event) => onView(event.currentTarget)} onContextMenu={onMenu} />
    </span>
  );
}
