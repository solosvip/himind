// 按意思搜命中的那张图、那一秒怎么写（搜索第 07 张，DESIGN.md「交互」按意思搜图片、视频）：
// 秒数照视频播放条的写法（1:04，一小时以上 1:02:05）；命中的不在列表那一行里（评论、推文串、引用里的）时，行下面那句话。
import type { SemanticMedia } from '../../bridge';
import { clockText } from '../../shared';

/** 命中的那一秒：1:04 */
export const hitTime = clockText;

/** 命中的不在列表那一行里（评论、推文串、引用里的）时，配图下面那一行画什么：一小张图加一句、只有一句（没有小图）；在行里、没命中是 null。
 * 画（TweetRow 的 HitNote）和估高（item-list 的 rowHeight）都照它，两边不会一边画了一边没估 */
export function hitNote(hit: SemanticMedia | null | undefined): 'thumb' | 'text' | null {
  if (!hit || hit.tile !== null) return null;
  return hit.thumb ? 'thumb' : 'text';
}

/** 「匹配到评论中的图片」「匹配到此收藏中的视频 1:04」 */
export function hitLabel(hit: SemanticMedia): string {
  const where = hit.comment ? '评论中的' : '此收藏中的';
  return hit.kind === 'image' ? `匹配到${where}图片` : `匹配到${where}视频${hit.second === null ? '' : ` ${hitTime(hit.second)}`}`;
}
