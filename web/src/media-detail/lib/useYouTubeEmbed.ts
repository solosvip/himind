// 视频详情里嵌着放 YouTube（YouTube这条线第 05 张）：播放区嵌后台给的本机中转页（embed），中转页里是 YouTube 官方的播放器。
// 这里管它到哪一步了：loading（框开着、YouTube 还没说能放）、ready（能放了）、blocked（YouTube 不给放：作者不许、要登录确认不是机器人……
// 播放区换回封面，点了去 YouTube 看）、offline（播放器程序要不来，或者等了 LOAD_LIMIT 还没说能放：多半没联网，点了再试一回）。
// seek：能放时叫中转页跳过去接着放、回 true；不能放回 false，用它的地方改在浏览器里从那一秒放。
// clock：放到第几秒（中转页在放时每 250 毫秒报一回，停下、跳过去时也报），文字稿照它跟着亮；开始放过以后才有，换了视频、再试一回从头算。
import { useCallback, useEffect, useMemo, useRef, useState } from 'react';
import { manualClock, type PlayClock } from '../../transcript';
import { readYouTube, seekMessage } from './youtubeMessages';

export type YouTubePhase = 'loading' | 'ready' | 'blocked' | 'offline';

/** 等 YouTube 说能放最多等多久（毫秒） */
export const LOAD_LIMIT = 20000;

export interface YouTubeEmbed {
  phase: YouTubePhase;
  /** 第几回开这个框：再试一回时换一个，框重新开 */
  round: number;
  frame: React.RefObject<HTMLIFrameElement | null>;
  seek(at: number): boolean;
  retry(): void;
  clock: PlayClock;
}

export function useYouTubeEmbed(embed: string | null): YouTubeEmbed {
  const frame = useRef<HTMLIFrameElement>(null);
  const [phase, setPhase] = useState<YouTubePhase>('loading');
  const [round, setRound] = useState(0);
  const ready = useRef(false);
  const clock = useMemo(() => manualClock(), []);

  useEffect(() => {
    clock.set(null);
    if (!embed) return;
    ready.current = false;
    // 一打开中转页也报一回 0 秒（还没开始放），那时不亮：开始放过以后才照它报的时间
    let started = false;
    setPhase('loading');
    const hear = (event: MessageEvent) => {
      if (!frame.current || event.source !== frame.current.contentWindow) return;
      const said = readYouTube(event.data);
      if (said?.type === 'ready') {
        ready.current = true;
        setPhase('ready');
      } else if (said?.type === 'state') started ||= said.playing;
      else if (said?.type === 'time') {
        if (started) clock.set(said.at);
      } else if (said?.type === 'error') setPhase('blocked');
      else if (said?.type === 'offline') setPhase('offline');
    };
    window.addEventListener('message', hear);
    const late = window.setTimeout(() => {
      if (!ready.current) setPhase((now) => (now === 'loading' ? 'offline' : now));
    }, LOAD_LIMIT);
    return () => {
      window.removeEventListener('message', hear);
      window.clearTimeout(late);
    };
  }, [embed, round, clock]);

  const seek = useCallback(
    (at: number) => {
      const target = frame.current?.contentWindow;
      if (!embed || phase !== 'ready' || !target) return false;
      target.postMessage(seekMessage(at), new URL(embed).origin);
      return true;
    },
    [embed, phase],
  );
  const retry = useCallback(() => setRound((n) => n + 1), []);
  return { phase, round, frame, seek, retry, clock };
}
