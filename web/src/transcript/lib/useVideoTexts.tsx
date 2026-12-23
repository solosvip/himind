// 「视频文字」那一行（推文详情、公众号原版下面的信息表共用；视频转文字待定第 29 张，公众号这条线第 25 张）：
// 列哪些视频、点了时间怎么放由用它的地方交进来，转不转、整理、翻译照 useTranscribeActions；没有视频的这一行不出（回 null）。
// 从关键词搜索的结果点开（marks 是搜的词）：文字稿里有它的那张卡片自己展开（待定第 44 张）。
import type { ReactNode } from 'react';
import type { Shell } from '../../bridge';
import type { PlayClock } from './playClock';
import { transcriptHas } from './searchHit';
import { useTranscribeActions } from './useTranscribeActions';
import { VideoTexts, type VideoText } from './VideoTexts';

export interface VideoTextsUse {
  onSettings?(): void;
  /** 点时间线里的时间：找到那个视频、从第几秒放 */
  onSeek(file: string, second: number): void;
  marks?: readonly string[];
  /** 那个视频放到哪（找得到它的地方才给）：卡片里正在说的那一句亮 */
  clockOf?(file: string): PlayClock;
}

export function useVideoTexts(shell: Shell, item: number, videos: readonly VideoText[], { onSettings, onSeek, marks, clockOf }: VideoTextsUse): ReactNode {
  const act = useTranscribeActions(shell, item, videos.length > 0, onSettings);
  if (videos.length === 0) return null;
  const openFor = marks?.length ? (videos.find((one) => transcriptHas(one.transcript, marks))?.file ?? null) : null;
  return (
    // 换了一条从头画：两条的视频常常都叫 2.mp4，上一条开着的卡片不跟过来
    <VideoTexts
      key={item}
      videos={videos}
      unset={act.unset}
      busy={act.busy}
      tidyOn={act.tidyOn}
      onStart={act.start}
      onTidy={act.tidy}
      translating={act.translating}
      translateFailed={act.translateFailed}
      onTranslate={act.translate}
      onSettings={onSettings}
      onSeek={onSeek}
      openFor={openFor}
      clockOf={clockOf}
    />
  );
}
