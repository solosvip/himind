// 视频的播放器「⋯」里播放速度下面的几项（待定第 26 张；媒体下载第 03 张，规格用户故事 43～45）：只算写什么，不碰页面，好单独测。
// 「清晰度」换着放：存好的那档放本机的，别的在线放，不动存着的那份；「下载视频 ▸」才是另下一档、换掉存着的那份。
// 视频上点右键，菜单最前面也是「下载视频 ▸」，下一级是同样的各档（qualityEntries，待定第 48 张）。
// 「导出视频 ▸」（下载与导出第 04 张）在「下载视频 ▸」下面，下一级也是各档、各写多大，不打勾：挑一档就导出那一档，资料库里那份不动。
// 列出 X 给的每一档（从小到大），每档写几 p 和按时长、码率估的大小；存好的那档打勾，正在下的那档写「在下」。
// 挑一档就叫后台另下（开关关着也下：用户自己点的），下好换掉原来那份；挑的就是已经存好的那档不再下。最后一项去 X 上看。
// 几 p 写成大家熟悉的常见几档（待定第 23 张）：X 给的 1080×606 写「720p」，不写看不出多清楚的「606p」；只改写出来的名字，
// 比对哪档存好了、下哪一档照真的几 p。两档写出来一样时只列一档。
import type { MenuEntry } from '../../parts';
import type { DetailVideo, VideoQuality } from '../../bridge';
import { videoRemoveEntries } from '../../media-files';
import { sizeText } from '../../shared';

/** 清晰度到这么多档还在一行里直接挑，再多放进下一级 */
const INLINE = 4;

/** 常见的几档（几 p 是短的那一边） */
const COMMON = [270, 360, 480, 720, 1080, 1440, 2160] as const;

/** 一档的名字：短边归到最近的常见一档，「720p」；离两档一样近时归大的那档 */
export function qualityName({ lines }: Pick<VideoQuality, 'lines'>): string {
  const near = COMMON.reduce<number>((best, one) => (Math.abs(one - lines) <= Math.abs(best - lines) ? one : best), COMMON[0]);
  return `${near}p`;
}

/** 写出来同名的几档只留一档：存好的、在下的那档优先（打勾、「在下」照旧对得上），不然留大的 */
function distinctQualities(video: DetailVideo): VideoQuality[] {
  const mine = (quality: VideoQuality) => quality.lines === video.lines && (video.state === 'done' || video.state === 'pending');
  const kept = new Map<string, VideoQuality>();
  for (const quality of video.qualities) {
    const name = qualityName(quality);
    const was = kept.get(name);
    if (!was || (!mine(was) && (mine(quality) || quality.lines > was.lines))) kept.set(name, quality);
  }
  return [...kept.values()];
}

/** 一档约多大：「约 17 MB」（写在同一行右边，每档都写） */
export const qualitySize = (quality: VideoQuality) => (quality.bytes === null ? '大小未知' : `约 ${sizeText(quality.bytes)}`);

/** 视频左上角那一句：在下哪一档、没下成；存好了、只从原网站看的不写。读不出画面大小的（几 p 是 0）不写几 p */
export function videoNote(video: DetailVideo): string | null {
  const name = video.lines > 0 ? qualityName(video) : '';
  if (video.state === 'pending') return name ? `正在下载 ${name}` : '正在下载';
  if (video.state === 'failed') return `${name ? `${name} ` : ''}下载失败${video.error ? `：${video.error}` : ''}`;
  return null;
}

/** 换清晰度放：现在放的是几 p（正在另下一档、没下成时放的还是原来那份，后台只说要下的是几 p，不知道是 null）、换成几 p */
export interface Playing {
  lines: number | null;
  pick(lines: number): void;
}

/** 播放器「⋯」里播放速度下面的几项：清晰度（能换的不止一档才有）、下载视频 ▸、导出视频 ▸（能下才有）、删除已下载的视频、在 X 上查看 */
export function videoEntries(
  video: DetailVideo,
  { playing, download, exportTo, remove, link, openLink }: {
    playing: Playing;
    download?: (lines: number) => void;
    /** 导出这一档（详情里才有） */
    exportTo?: (lines: number) => void;
    /** 删除已下载的视频（存好了才出这一项） */
    remove?: () => void;
    link: string | null;
    openLink(url: string): void;
  },
): MenuEntry[] {
  const entries: MenuEntry[] = [];
  const playable = playableQualities(video);
  if (playable.length > 1 && playable.length <= INLINE)
    entries.push({
      kind: 'choices',
      label: '清晰度',
      options: playable.map((quality) => ({
        label: qualityName(quality),
        checked: quality.lines === playing.lines,
        onSelect: () => playing.pick(quality.lines),
      })),
    });
  else if (playable.length > 1)
    entries.push({
      label: '清晰度',
      value: playing.lines === null ? undefined : qualityName({ lines: playing.lines }),
      submenu: playable.map((quality) => ({
        label: qualityName(quality),
        value: stored(video, quality.lines) ? '已下载' : undefined,
        checked: quality.lines === playing.lines,
        radio: true,
        onSelect: () => {
          if (quality.lines !== playing.lines) playing.pick(quality.lines);
        },
      })),
    });
  if (download && video.qualities.length > 0) entries.push({ label: '下载视频', submenu: qualityEntries(video, download) });
  if (exportTo && video.qualities.length > 0) entries.push({ label: '导出视频', submenu: qualityEntries(video, exportTo, false) });
  if (remove) entries.push(...videoRemoveEntries(video.state, remove, false));
  if (link) entries.push({ label: '在 X 上查看', onSelect: () => openLink(link) });
  return entries;
}

/** 换清晰度时能挑的几档：现在这份、存好的那份，和 X 给了地址、能在线放的；写出来一样的只留一档 */
export const playableQualities = (video: DetailVideo): VideoQuality[] =>
  distinctQualities(video).filter((quality) => quality.lines === video.lines || quality.src !== null);

const stored = (video: DetailVideo, lines: number) => lines === video.lines && video.state === 'done';

/** 不挑清晰度时放的是几 p；正在另下一档、没下成时不知道，是 null */
export const currentLines = (video: DetailVideo): number | null => (video.state === 'pending' || video.state === 'failed' ? null : video.lines);

/** 放这一档的地址：现在这份（null）放 video.src（存好了是本机的），别的在线放 */
export const qualitySrc = (video: DetailVideo, lines: number | null): string | null =>
  lines === null || lines === currentLines(video) ? video.src : (video.qualities.find((one) => one.lines === lines)?.src ?? video.src);

/** 各档那几行（详情里视频上点右键的「下载视频 ▸」下一级就是它们，待定第 48 张）。ticked：下载的存好的那档打勾、点了不再下；
 *  导出的不打勾，哪档都能点（存好的那档原样拷，别的从 X 取） */
export function qualityEntries(video: DetailVideo, pick: (lines: number) => void, ticked = true): MenuEntry[] {
  return distinctQualities(video).map((quality) => ({
    label: qualityName(quality),
    value: quality.lines === video.lines && video.state === 'pending' ? `正在下载 · ${qualitySize(quality)}` : qualitySize(quality),
    ...(ticked ? { checked: stored(video, quality.lines), radio: true } : {}),
    onSelect: () => {
      if (!ticked || !stored(video, quality.lines)) pick(quality.lines);
    },
  }));
}
