// 多集的视频那一列怎么露、一行写什么（哔哩哔哩这条线第 07 张，2026-12-24 用户在小样里选「就这样排」）：
// 六集以内全列；多的先收着，只露五行，正在看的那一集在第二行（头尾贴边），「展开全部」看整列。
import type { VideoPart } from '../../bridge';
import { clockText } from '../../shared';

/** 收着时露几行 */
export const SHOWN = 5;
/** 多过这么多集才收着 */
const FOLD_OVER = 6;

export interface Layout {
  /** 太多、先收着（有「展开全部」） */
  folds: boolean;
  /** 露出来的第一行、一共几行 */
  first: number;
  count: number;
}

/** at：正在看的是第几行（从 0 数）；all：点了「展开全部」 */
export function layout(total: number, at: number, all: boolean): Layout {
  const folds = total > FOLD_OVER;
  if (!folds || all) return { folds, first: 0, count: total };
  return { folds, first: Math.max(0, Math.min(total - SHOWN, at - 1)), count: SHOWN };
}

/** 「已下载 3 集 · 总长 3 小时 12 分」；一集都没下的不写前一半，有一集不知道多长就不写总长 */
export function summary(parts: readonly VideoPart[]): string {
  const done = parts.filter((one) => one.state === 'done').length;
  const known = parts.every((one) => one.seconds !== null);
  const total = parts.reduce((sum, one) => sum + (one.seconds ?? 0), 0);
  return [done > 0 && `已下载 ${done} 集`, known && total > 0 && `总长 ${lengthText(total)}`].filter(Boolean).join(' · ');
}

/** 「3 小时 12 分」「42 分」；不到一分钟写秒 */
export function lengthText(seconds: number): string {
  if (seconds < 60) return `${Math.round(seconds)} 秒`;
  const minutes = Math.round(seconds / 60);
  const hours = Math.floor(minutes / 60);
  const rest = minutes % 60;
  return [hours > 0 && `${hours} 小时`, (rest > 0 || hours === 0) && `${rest} 分`].filter(Boolean).join(' ');
}

/** 一行右边写什么：在下的写到几成，没下成的写「下载失败」，别的写多长 */
export function sideText(part: VideoPart): string {
  if (part.state === 'pending') return part.progress === null ? '等待下载' : `${part.progress}%`;
  if (part.state === 'failed') return '下载失败';
  return part.seconds === null ? '' : clockText(part.seconds);
}

/** 鼠标停在一行上：点了会怎样 */
export function rowTip(part: VideoPart): string {
  if (part.state === 'done') return '播放这一集';
  if (part.state === 'pending') return '下载完成后播放这一集';
  if (part.state === 'failed') return part.error ? `${part.error}，点击重新下载` : '点击重新下载';
  if (part.state === 'gone') return '原视频已不可访问';
  return '下载并播放这一集';
}
