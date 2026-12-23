// 图片墙一张卡片多高：图按原图比例（不裁），太扁的垫到 photo-min-h，搜索时多一行文件名。没有字数要估，算出来就是画出来的
import type { Item } from '../../bridge';
import { tokenPx, tokenText } from '../../parts';

/** 原图的宽 / 高；后台还不知道多大的当正方形 */
export const photoRatio = (item: Item): number => {
  const image = item.media?.[0];
  return image && image.width > 0 && image.height > 0 ? image.width / image.height : 1;
};

export interface PhotoMetrics {
  /** 图最矮这么高 */
  min: number;
  /** 文件名那一行连它上面的空 */
  name: number;
}

export const estimatePhoto = (item: Item, colW: number, m: PhotoMetrics, named: boolean): number =>
  Math.max(m.min, colW / photoRatio(item)) + (named ? m.name : 0);

let metrics: PhotoMetrics | null = null;

export function photoMetrics(): PhotoMetrics {
  if (metrics) return metrics;
  const line = Number(tokenText('--type-ui').match(/px\/(\d+(?:\.\d+)?)px/)?.[1] ?? 0);
  metrics = { min: tokenPx('--photo-min-h'), name: tokenPx('--sp-8') + line };
  return metrics;
}
