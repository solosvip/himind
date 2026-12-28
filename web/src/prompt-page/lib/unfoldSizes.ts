// 展开的那一块多大（图片）：画面尽量大，最多占满眼前这一屏；字那一栏定宽。一条里几张图比例不一样时，每张各按自己的比例长，
// 画面那一栏照最宽的那张留着，换看另一张时字那一栏不动。窄得摆不下两栏的，图在上、字在下。
import type { Shot } from './pictureRows';

export interface UnfoldSizes {
  /** 图在上、字在下 */
  stacked: boolean;
  /** 画面和字之间 */
  gap: number;
  /** 画面那一栏多宽 */
  lane: number;
  /** 每张画多大 */
  shots: readonly { width: number; height: number }[];
  /** 画面底下那一行小图连它上面的空；只有一张的是 0 */
  under: number;
}

/** 展开的那块上下各留多少（--prompt-pad）、小图那一行多高（--prompt-thumbs-h），从令牌读了传进来 */
export interface UnfoldSpace {
  pad: number;
  thumbs: number;
}

/** 只差一点点的（1080×603 和 1080×589）当成一样，换看时不抖 */
const LIKE = 0.03;
/** 小图放大到它自己的一又四分之一为止，再大就糊了 */
const STRETCH = 1.25;

export function unfoldSizes(shots: readonly Shot[], width: number, view: number, { pad, thumbs }: UnfoldSpace): UnfoldSizes {
  const stacked = width < 720, wide = width >= 1400, gap = stacked ? 20 : wide ? 56 : 40;
  const words = wide ? 480 : width >= 1000 ? 372 : Math.round(width * 0.4), lane = stacked ? width : width - words - gap;
  const under = shots.length > 1 ? thumbs : 0, high = (stacked ? view * 0.6 : view - 2 * pad - 72) - under;
  const first = shots[0] ? shots[0].fullWidth / shots[0].fullHeight : 1;
  const most = Math.max(...shots.map((one) => one.fullWidth)) * STRETCH;
  const sizes = shots.map(({ fullWidth, fullHeight }) => {
    const own = fullWidth / fullHeight, ratio = Math.abs(own / first - 1) < LIKE ? first : own, w = Math.min(lane, most, high * ratio);
    return { width: Math.round(w), height: Math.round(w / ratio) };
  });
  return { stacked, gap, lane: stacked ? width : Math.max(0, ...sizes.map((one) => one.width)), shots: sizes, under };
}
