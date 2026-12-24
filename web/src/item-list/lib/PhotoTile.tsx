// 图片墙上的一张（图片页第 01 张，照原型「一行行对齐」）：平时只有图、没有字；指到了，名字和日期淡淡压在图的底部，右上角出按钮。
// 摆在哪、多大由墙算（long-list 的 RowWall、photoRows.ts）；很长的截图只露上半截，左下角写「长图」；很小的图不放大，四周垫一块底。
// 小图先垫着，格子大了再盖上清楚的一份（photoSrc）；动图平时停着第一格，指到了才盖上会动的原文件。搜索结果里名字一直露着，搜到的词标黄。
// 选中的那一圈、右上角的星和按钮和别的图墙一样（wallCard.css、CardCorner.tsx）。点开的那张大图在外面时，这一格空着（photoSpot.ts）。
import { useRef, useState } from 'react';
import { localOriginal, photoSrc, type Item } from '../../bridge';
import type { PhotoBox } from '../../long-list';
import { Marked, Picture } from '../../parts';
import { dateText } from '../../shared';
import { CardCorner } from './CardCorner';
import { photoName } from './photoName';
import { usePhotoFrame } from './photoSpot';
import type { RowActions } from './RowButtons';
import './photoTile.css';

/** 比这窄、比这矮的一格放不下名字和三颗按钮：只留日期和星标 */
const TIGHT = { w: 150, h: 96 };
/** 搜索结果里名字最要紧：比这窄的一格不写日期，全让给名字 */
const DATED = 240;

export function PhotoTile({ item, box, now, actions, marks }: { item: Item; box: PhotoBox; now: Date; actions: RowActions; marks?: readonly string[] }) {
  const image = item.media?.[0];
  const gif = image?.moving === true;
  const [play, setPlay] = useState(false);
  const { inner } = box;
  const thumb = image?.thumb ?? null;
  const sharp = play ? localOriginal(thumb) : photoSrc(thumb, (inner?.w ?? box.w) * devicePixelRatio, image?.width || Infinity);
  const at = inner && { inset: 'auto', left: inner.x, top: inner.y, width: inner.w, height: inner.h };
  const tight = box.w < TIGHT.w || box.h < TIGHT.h;
  const name = photoName(item.lead);
  const frame = useRef<HTMLDivElement>(null);
  const away = usePhotoFrame(item.id, frame);
  return (
    <div
      ref={frame}
      className="card-img photo-frame"
      data-away={away || undefined}
      data-kind={box.kind}
      data-tight={tight || undefined}
      data-named={marks ? '' : undefined}
      onPointerEnter={gif ? () => setPlay(true) : undefined}
      onPointerLeave={gif ? () => setPlay(false) : undefined}
    >
      <Picture src={thumb} alt={item.lead} style={at} />
      {sharp !== thumb && <Picture key={sharp} className="photo-over" src={sharp} style={at} />}
      {(gif || box.kind === 'long') && <span className="card-tag photo-kind">{gif ? 'GIF' : '长图'}</span>}
      <span className="photo-note" data-content="">
        {(!tight || marks) && <b>{marks ? <Marked text={item.lead} words={marks} /> : name}</b>}
        {(!marks || box.w >= DATED) && <span>{dateText(item.savedAt, now)}</span>}
      </span>
      <CardCorner item={item} actions={actions} />
    </div>
  );
}
