// 图片墙上点开一张以后画多大、放哪（图片页第 01 张，照原型的点开）：只算数，不碰页面。
// - 一般的：不裁、整张放进那块地方里最大，放在正中；原图不大的最多放到两倍，再大就糊。
// - 手机长截图：照看得清字的宽，放不下的往下滚。
// - 特别扁的：照看得清的高，比那块地方宽的往右划；只宽出一点点的就整张放进来，不为几十个点让人划。
// - 很小的：不放大，四周垫一块和墙上一样的底。
// 宽高和那块地方同一个奇偶，正中间时两边留白一样、位置都是整数点。
import { evenLike, photoKind, smallIn, type PhotoSize, type Rect } from '../../long-list';

export interface OpenBox extends Rect {
  /** 这个方向上放不下、要滚着看 */
  along?: 'x' | 'y';
  /** 很小的图在底里摆在哪 */
  inner?: Rect;
}

/** 长截图：两倍屏上原样大小，最窄、最宽到这 */
const LONG_W = [390, 880] as const;
/** 扁图最高占那块地方的多少 */
const PANO_H = 0.72;
/** 扁图宽出去不到这么多：整张放进来 */
const PANO_SLACK = 40;
/** 很小的图那块底：宽最多是高的这么多倍 */
const SMALL_W = 1.6;
/** 原图不够大时最多放到几倍 */
const BLOW_UP = 2;

export function openBox(p: PhotoSize, area: Rect): OpenBox {
  const known = p.w > 0 && p.h > 0;
  const ratio = known ? p.w / p.h : 1;
  const middle = (wide: number, high: number): Rect => {
    const [w, h] = [evenLike(wide, area.w), evenLike(high, area.h)];
    return { x: area.x + (area.w - w) / 2, y: area.y + (area.h - h) / 2, w, h };
  };
  const fit = () => {
    const w = Math.min(area.w, area.h * ratio, known ? p.w * BLOW_UP : Infinity);
    return middle(w, w / ratio);
  };
  const kind = photoKind(p);
  if (kind === 'long') {
    const w = Math.min(area.w, LONG_W[1], Math.max(p.w / 2, LONG_W[0]));
    return w / ratio > area.h ? { ...middle(w, area.h), along: 'y' } : middle(w, w / ratio);
  }
  if (kind === 'pano') {
    const h = Math.min(area.h * PANO_H, p.h / 2);
    return h * ratio > area.w + PANO_SLACK ? { ...middle(area.w, h), along: 'x' } : fit();
  }
  if (kind === 'small') {
    const box = middle(Math.min(area.w, area.h * SMALL_W), area.h);
    return { ...box, inner: smallIn(p, box.w, box.h) };
  }
  return fit();
}
