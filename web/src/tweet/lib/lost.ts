// 原网站拿不到时的替换图（媒体下载第 01 张）：哪几张要备着替换图（写什么字在 parts 的 unavailableLabel）。
// 只有不在本机的才会拿不到：不下载、从原网站看的（拿不来时换上），和后台记着原网站已经说没有了的（直接画）。本机存好的打不开照旧露浅灰底。
import type { DetailMedium, Media } from '../../bridge';
import { unavailableLabel } from '../../parts';

/** 地址是原网站的（不下载的），不是本机存的 */
export const fromSite = (src: string | null) => src !== null && /^https?:\/\//.test(src);

/** 详情里的一张：拿不到了、从原网站看的，备着替换图的字 */
export const detailLost = (one: Pick<DetailMedium, 'kind' | 'state'>) =>
  one.state === 'gone' || one.state === 'remote' ? unavailableLabel(one.kind) : undefined;

/** 列表里的一张：后台说拿不到了的、缩略图是原网站地址的，备着替换图的字 */
export const listLost = (one: Media) => (one.gone || fromSite(one.thumb) ? unavailableLabel(one.kind) : undefined);
