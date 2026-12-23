// 按意思搜命中的那张图不在列表那一行里（评论、推文串、引用里的；搜索第 07 张）：配图下面一行，一小张框着的图（视频是封面）加一句「匹配到评论中的图片」。
// 没有小图的（评论里的动图没缩略图）只写那句话。改了样子，item-list 的 rowHeight.ts 里估的高照着改。
import type { SemanticMedia } from '../../bridge';
import { Picture } from '../../parts';
import { hitLabel, hitTime } from './hit';
import './tweet.css';

/** 压在图右下角的那一秒（1:04）：放在一个定了位的框里 */
export function HitTime({ second }: { second: number }) {
  return <span className="tw-media-badge tw-media-time">{hitTime(second)}</span>;
}

export function HitNote({ hit }: { hit: SemanticMedia }) {
  return (
    <div className="tw-hit-note">
      {hit.thumb && <Picture className="tw-hit-thumb" src={hit.thumb} hit />}
      <span>{hitLabel(hit)}</span>
    </div>
  );
}
