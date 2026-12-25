// 几张里夹着的视频的「视频文字」那一行（Instagram这条线第 07 张）：几段各一颗胶囊，点转好的在这一行下面展开卡片，
// 和推文、公众号原版下面那一行同一份（transcript 模块的 useVideoTexts）。第几个照夹着的视频数，和 内容.md 一样。
// 点卡片里的时间：轮播翻到那一张，滚回眼前，从那一秒放。正在放的那段说到哪一句，卡片里哪一句亮。
import { useMemo, useRef, type ReactNode, type RefObject } from 'react';
import { flushSync } from 'react-dom';
import type { NoteImage, Shell } from '../../bridge';
import { useVideoTexts, videoClock, type PlayClock } from '../../transcript';
import type { Flip } from './Carousel';

export interface ClipTexts {
  /** 没有夹着视频的是 null */
  row: ReactNode;
  /** 交给轮播 */
  flip: RefObject<Flip | null>;
}

export function useClipTexts(
  shell: Shell,
  item: number,
  images: readonly NoteImage[],
  root: RefObject<HTMLElement | null>,
  more: { onSettings?: () => void; marks?: readonly string[] },
): ClipTexts {
  const flip = useRef<Flip | null>(null);
  const videos = images.flatMap((one) => (one.video ? [one.video] : []));
  const latest = useRef(images);
  latest.current = images;
  const placeOf = (file: string) => latest.current.findIndex((one) => one.video?.file === file);
  const clipAt = (index: number) => root.current?.querySelectorAll('.note-slide')[index]?.querySelector('video');
  const onSeek = (file: string, second: number) => {
    const index = placeOf(file);
    if (index < 0) return;
    // 没翻到过的那一格还没有视频，翻过去当场画出来
    flushSync(() => flip.current?.(index));
    // 滚的是图那一块，不是视频自己：正滑着的那一格还在框外面，拿它滚会把整排图带歪
    root.current?.querySelector('.note-media')?.scrollIntoView({ block: 'center' });
    const video = clipAt(index);
    if (!video) return;
    video.currentTime = second;
    void video.play().catch(() => {});
  };
  // 一段一份，记着：每回画都给新的，卡片会一回回重新去听
  const clockOf = useMemo(() => {
    const made = new Map<string, PlayClock>();
    return (file: string) => made.get(file) ?? made.set(file, videoClock(() => clipAt(placeOf(file)))).get(file)!;
  }, []);
  const row = useVideoTexts(
    shell,
    item,
    videos.map((one, k) => ({ file: one.file, number: k + 1, transcript: one.transcript, silent: one.silent })),
    { ...more, onSeek, clockOf },
  );
  return { row, flip };
}
