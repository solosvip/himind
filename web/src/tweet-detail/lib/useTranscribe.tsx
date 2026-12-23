// 推文详情里视频的「转写」（视频转文字第 01 张；待定第 29 张改成属性表里「视频文字」一行胶囊加一张卡片，transcript 模块的 useVideoTexts，公众号也用它）。
// 时间线里点时间：滚回那个视频、从那一秒放（tweet 模块的 playFrom）；只在这一条的详情里找（root），换条时上一条的详情还留着一会儿，两条的视频常常都叫 2.mp4。
// 列哪些视频在 detailVideos；没有视频的这一行不出（回 null）。卡片里正在说的那一句跟着那个视频放到哪亮（同样在 root 里照文件名找）。
import { useMemo, type ReactNode, type RefObject } from 'react';
import type { Detail, Shell } from '../../bridge';
import { useVideoTexts, videoClock, type PlayClock } from '../../transcript';
import { playFrom, videoOf } from '../../tweet';
import { detailVideos } from './detailVideos';

/** marks：从关键词搜索的结果点开时搜的词——文字稿里有它的那张卡片自己展开（待定第 44 张） */
export function useTranscribe(shell: Shell, item: number, detail: Detail | null, root: RefObject<HTMLElement | null>, onSettings?: () => void, marks?: readonly string[]): ReactNode {
  const videos = useMemo(() => (detail ? detailVideos(detail) : []), [detail]);
  const onSeek = (file: string, second: number) => void (root.current && playFrom(file, second, root.current));
  // 一个文件一份，记着：每回画都给新的，卡片会一回回重新去听
  const clockOf = useMemo(() => {
    const made = new Map<string, PlayClock>();
    return (file: string) => made.get(file) ?? made.set(file, videoClock(() => root.current && videoOf(file, root.current))).get(file)!;
  }, [root]);
  return useVideoTexts(shell, item, videos, { onSettings, onSeek, marks, clockOf });
}
