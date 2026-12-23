// 图片墙里的一张（拖进来的图片，电脑上的文件第 02 张）：只有图，原图比例、不裁（扁到不够点的垫浅灰底、整张缩在里面）；
// 动图左下角写「GIF」，文件名悬停时说；搜索结果里下面多一行文件名，搜到的词标黄。
// 摆在哪、选中的那一圈、右上角的星和按钮和别的图墙一样（wallCard.css、CardCorner.tsx）。改了样子，photoHeight.ts 里算的高照着改。
import type { Item } from '../../bridge';
import { Marked, Picture } from '../../parts';
import { CardCorner } from './CardCorner';
import { photoRatio } from './photoHeight';
import type { RowActions } from './RowButtons';
import './photoCard.css';

export function PhotoCard({ item, actions, marks }: { item: Item; actions: RowActions; marks?: readonly string[] }) {
  const image = item.media?.[0];
  return (
    <>
      <div className="card-img photo-card-img" style={{ aspectRatio: String(photoRatio(item)) }} data-tip={item.lead}>
        <Picture src={image?.thumb ?? null} alt={item.lead} />
        {/\.gif$/i.test(item.lead) && <span className="card-tag photo-card-tag">GIF</span>}
        <CardCorner item={item} actions={actions} />
      </div>
      {marks && (
        <div className="photo-card-name" data-content="">
          <Marked text={item.lead} words={marks} />
        </div>
      )}
    </>
  );
}
