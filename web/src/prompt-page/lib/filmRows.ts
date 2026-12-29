// 一条视频的时间怎么摊成一条线：分成几截、每一截摆哪几格画面、横着的一处是第几秒。墙上那条细线（FilmRule）和点开以后的进度条（FilmPlayer）照的是同一份。
import type { Cut } from './filmCuts';

/** 挨着摆的一截 */
export interface FilmPart extends Cut {
  /** 从左边算 */
  x: number;
  w: number;
}

export interface FilmLine {
  w: number;
  parts: FilmPart[];
}

/** 几截照秒数分一行，边都落在整数上；剪得很碎的，缝也跟着小 */
export function oneLine(cuts: readonly Cut[], w: number, most: number): FilmLine {
  const gap = Math.min(most, Math.floor(w / cuts.length / 4)), start = cuts[0]!.from, long = cuts.at(-1)!.to - start, room = w - gap * (cuts.length - 1);
  const edge = (seconds: number) => Math.round((room * (seconds - start)) / long);
  return { w, parts: cuts.map((one, k) => ({ ...one, x: edge(one.from) + gap * k, w: edge(one.to) - edge(one.from) })) };
}

type Frame = { at: number; src: string };

/** 这一截摆哪几格画面：摆得下几张，就从它自己的那几格里匀着挑；一格都没有的用离它最近的 */
export function shotsFor({ from, to, w }: Pick<FilmPart, 'from' | 'to' | 'w'>, frames: readonly Frame[], each: number): string[] {
  const own = frames.filter((one) => one.at >= from && one.at < to), count = Math.min(own.length, Math.max(1, Math.round(w / each)));
  if (!own.length) {
    const near = frameAt((from + to) / 2, frames);
    return near ? [near] : [];
  }
  return Array.from({ length: count }, (_, k) => own[Math.floor(((k + 0.5) * own.length) / count)]!.src);
}

/** 离这一刻最近的那一格 */
export function frameAt(seconds: number, frames: readonly Frame[]): string | null {
  const off = (one: Frame) => Math.abs(one.at - seconds);
  return frames.reduce<Frame | null>((best, one) => (best && off(best) <= off(one) ? best : one), null)?.src ?? null;
}

/** 横着的一处是哪一截 */
export const partAt = ({ parts }: FilmLine, x: number): FilmPart => parts.find((_, n) => x < (parts[n + 1]?.x ?? Infinity))!;

/** 横着的一处是第几秒 */
export function timeAt(line: FilmLine, x: number): number {
  const { from, to, x: left, w } = partAt(line, x);
  return Math.min(to - 0.05, Math.max(from, from + ((x - left) / w) * (to - from)));
}

/** 放到第几秒时在第几截 */
export function partIn({ parts }: FilmLine, seconds: number): number {
  const found = parts.findIndex((one) => seconds < one.to);
  return found < 0 ? parts.length - 1 : found;
}

/** 第几秒在横着的哪一处 */
export function spotAt(line: FilmLine, seconds: number): number {
  const { from, to, x, w } = line.parts[partIn(line, seconds)]!;
  return x + w * Math.min(1, Math.max(0, (seconds - from) / (to - from)));
}
