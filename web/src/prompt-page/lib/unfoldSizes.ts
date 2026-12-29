// 展开的那一块多大：画面尽量大，最多占满眼前这一屏；字那一栏定宽。窄得摆不下两栏的，画面在上、字在下。
// 图片：一条里几张图比例不一样时，每张各按自己的比例长，画面那一栏照最宽的那张留着，换看另一张时字那一栏不动。
// 视频：画面底下还有一条胶片（就是进度条）和播放那一行。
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

/** 画面和字怎么分这一块宽，画面那边连底下的东西最多多高 */
function split(width: number, view: number, pad: number) {
  const stacked = width < 720, wide = width >= 1400, gap = stacked ? 20 : wide ? 56 : 40;
  const words = wide ? 480 : width >= 1000 ? 372 : Math.round(width * 0.4);
  return { stacked, gap, lane: stacked ? width : width - words - gap, most: stacked ? view * 0.6 : view - 2 * pad - 72 };
}

/** 画面矮的时候，字最多撑到多高；没有画面的（alone）能占满眼前这一屏 */
export function mostWords(view: number, pad: number, stacked: boolean, alone: boolean): number {
  const room = view - 2 * pad - 72, most = stacked ? 480 : Math.min(room, 640);
  return alone ? Math.max(most, room) : most;
}

export function unfoldSizes(shots: readonly Shot[], width: number, view: number, { pad, thumbs }: UnfoldSpace): UnfoldSizes {
  const { stacked, gap, lane, most: room } = split(width, view, pad), under = shots.length > 1 ? thumbs : 0, high = room - under;
  const first = shots[0] ? shots[0].fullWidth / shots[0].fullHeight : 1;
  const most = Math.max(...shots.map((one) => one.fullWidth)) * STRETCH;
  const sizes = shots.map(({ fullWidth, fullHeight }) => {
    const own = fullWidth / fullHeight, ratio = Math.abs(own / first - 1) < LIKE ? first : own, w = Math.min(lane, most, high * ratio);
    return { width: Math.round(w), height: Math.round(w / ratio) };
  });
  return { stacked, gap, lane: stacked ? width : Math.max(0, ...sizes.map((one) => one.width)), shots: sizes, under };
}

export interface FilmSizes {
  stacked: boolean;
  gap: number;
  /** 画面多大 */
  width: number;
  height: number;
  /** 底下那条胶片多高；没有能放的是 0 */
  track: number;
  /** 画面底下一共多高 */
  under: number;
}

export interface FilmSpaces {
  pad: number;
  /** 胶片最矮、最高；没有一格格画面的，只是几截细条 */
  least: number;
  most: number;
  bare: number;
  /** 画面和胶片之间；播放那一行 */
  above: number;
  bar: number;
  /** 没有能放的：封面底下那几句一共多高，照画面多宽算 */
  told?(width: number): number;
}

/** 视频的：画面照它自己的比例，不怕放大（视频本来就是放大看的） */
export function filmSizes(
  { width: w, height: h, src, frames }: { width: number; height: number; src: string | null; frames: readonly unknown[] }, width: number, view: number,
  { pad, least, most, bare, above, bar, told }: FilmSpaces,
): FilmSizes {
  const { stacked, gap, lane, most: room } = split(width, view, pad);
  const track = src === null ? 0 : frames.length ? Math.min(most, Math.max(least, Math.round(((lane / 6) * 9) / 16))) : bare;
  // 句子再多，封面也留一半，多的在里面滚
  const listed = src === null ? Math.min(told?.(lane) ?? 0, Math.round(room / 2)) : 0, under = track ? above + track + bar : listed && above + listed;
  const high = Math.min((lane * h) / w, room - under);
  return { stacked, gap, width: Math.round((high * w) / h), height: Math.round(high), track, under };
}
