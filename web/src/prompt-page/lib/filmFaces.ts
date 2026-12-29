// 一格 16:9 里平时露哪几张画面。横的铺满；竖的、方的铺满要裁掉一大半：有一格格画面的，并排摆两三个时刻，正好摆满；只有一张封面的居中，背后垫一张虚的。
import type { Clip } from './filmClip';

export interface Still {
  /** 从左到右摆哪几张；空的是只有一张、摆不满 */
  panes: readonly string[];
  /** 指着时在第几张里放 */
  stage: number;
  /** 摆不满时的那一张和它的宽高比 */
  src: string;
  ratio: number;
}

const CELL = 16 / 9;
/** 比这再方、再竖的，铺满就裁得太多了 */
const WIDE = 1.25;

export function stillOf(clip: Pick<Clip, 'frames' | 'cover' | 'width' | 'height'> | undefined): Still | null {
  const first = clip?.cover?.src ?? clip?.frames[0]?.src;
  if (!clip || !first) return null;
  const from = clip.cover ?? clip, ratio = from.width / from.height, { frames } = clip;
  if (ratio >= WIDE) return { panes: [first], stage: 0, src: first, ratio };
  const count = Math.max(2, Math.min(3, Math.round(CELL / ratio)));
  if (frames.length < count) return { panes: [], stage: 0, src: first, ratio };
  const panes = Array.from({ length: count }, (_, n) => frames[Math.floor(((n + 0.5) * frames.length) / count)]!.src);
  return { panes, stage: count === 3 ? 1 : 0, src: first, ratio };
}
