// 拖进来的图片在窗口里该读哪一份（图片页第 01 张）：列表给的是 640 宽的小图（himind://files/thumb/<编号>/1.webp?v=…）。
// 图片墙上格子大了用大一档的 2.webp（1920 宽，后台 LocalThumbnails 要到了才做）；动图指到了放原文件，它自己会动。
const THUMB = /^himind:\/\/files\/thumb\/(\d+)\/1\.webp(\?v=local-\d+)$/;

/** shown 是画出来多宽（屏幕上的点，两倍屏已经乘过），whole 是原图多宽：原图本来就不大的，大一档也不会更清楚 */
export function photoSrc(thumb: string | null, shown: number, whole: number): string | null {
  return thumb && Math.min(shown, whole) > SMALL * ENOUGH ? thumb.replace(THUMB, 'himind://files/thumb/$1/2.webp$2') : thumb;
}

/** 小图多宽；放大到这么多倍以内看不出糊 */
const SMALL = 640;
const ENOUGH = 1.15;

/** 原文件（外框 ListImage 认的写法）；不是拖进来的那种地址就还用它自己 */
export const localOriginal = (thumb: string | null) => thumb?.replace(THUMB, 'himind://files/local/$1/original') ?? null;
