// 放大看时最底下那一条左头写的：叫什么、原图多大、哪天收的（图片页第 01 张）。窄了先收起日期，再收起尺寸，名字留到最后。
import type { Item } from '../../bridge';
import { photoName } from '../../item-list';
import { dateText } from '../../shared';
import './photoFacts.css';

export function PhotoFacts({ item }: { item: Item }) {
  const image = item.media?.[0];
  return (
    <span className="photo-facts" data-content="">
      <b data-tip={item.lead}>{photoName(item.lead)}</b>
      {image && image.width > 0 && (
        <span>
          {image.width} × {image.height}
        </span>
      )}
      <span>{dateText(item.savedAt, new Date())}</span>
    </span>
  );
}
