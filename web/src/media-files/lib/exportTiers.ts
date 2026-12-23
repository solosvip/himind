// 导出 YouTube 视频挑几 p（YouTube这条线第 10 张，2026-12-18 用户在问答台 b9c8 选了「照推文那样，导出时在下一级挑」「要，列出 1440p、2160p」）：
// 「导出 ▸ 视频 ▸」下一级列哪几档。照列表那一行记的画面宽高（存的时候记的是最清楚那一档）算这条最高几 p，几条一起的照最清楚的那条；
// 几 p 照短的那条边算，宽银幕（1920×800 这种）照长边折成 16:9 算（YouTube 也叫它 1080p）。没记宽高的照 1080p。
// 1080p 以上要借这台 Mac 上的 ffmpeg 转格式，后台说找不到（converter 不是 true）就不列。只剩一档、不全是 YouTube 视频的不分档（照旧一项「视频」）。
import type { Item } from '../../bridge';

/** 能挑的几档（从高到低） */
export const TIERS = [2160, 1440, 1080, 720, 480, 360] as const;
/** 不挑时后台照这一档；比它高的要转格式 */
export const STANDARD_LINES = 1080;

/** 宽高这样的视频叫几 p */
export function linesOf(width: number, height: number): number {
  const short = Math.min(width, height);
  const long = Math.max(width, height);
  return Math.max(short, Math.round((long * 9) / 16));
}

/** 「导出 ▸ 视频 ▸」下一级的几档（从高到低）；空的是不分档 */
export function exportTiers(items: readonly Item[], converter: boolean): number[] {
  if (!items.length || !items.every((item) => item.source === 'youtube')) return [];
  const top = Math.max(
    ...items.map((item) => {
      const video = item.media.find((one) => one.kind === 'video');
      return video && video.width > 0 && video.height > 0 ? linesOf(video.width, video.height) : STANDARD_LINES;
    }),
  );
  // 差一点点的也算（1920×1078 这种叫 1080p）
  const tiers = TIERS.filter((lines) => lines <= top * 1.02 && (lines <= STANDARD_LINES || converter));
  return tiers.length > 1 ? tiers : [];
}

/** 菜单里那一档怎么写：1440p、2160p 带上大家熟悉的叫法 */
export const tierName = (lines: number) => (lines === 2160 ? '2160p（4K）' : lines === 1440 ? '1440p（2K）' : `${lines}p`);
