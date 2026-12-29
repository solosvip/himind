// 指着墙上一格时放起来的那段视频：不出声，一直循环。头一格画出来以前是透的，底下露着封面；移开先淡掉再拆。
import { useEffect, useImperativeHandle, useRef, useState, type Ref } from 'react';

export interface LiveHandle {
  go(seconds: number): void;
}

export interface LiveFilmProps {
  src: string;
  /** 正淡掉 */
  gone: boolean;
  /** 放到第几秒，每一帧说一次 */
  onTime(seconds: number): void;
  /** 放不了 */
  onLost(): void;
  ref: Ref<LiveHandle>;
}

export function LiveFilm({ src, gone, onTime, onLost, ref }: LiveFilmProps) {
  const video = useRef<HTMLVideoElement>(null), want = useRef<number | null>(null), [ready, setReady] = useState(false);
  const latest = useRef(onTime);
  latest.current = onTime;
  useImperativeHandle(ref, () => ({
    go(seconds) {
      const el = video.current!;
      if (!el.readyState || el.seeking) want.current = seconds;
      else el.currentTime = seconds;
    },
  }), []);
  useEffect(() => {
    if (!ready || gone) return;
    let id = requestAnimationFrame(function step() {
      const el = video.current!;
      if (!el.seeking) latest.current(el.currentTime);
      id = requestAnimationFrame(step);
    });
    return () => cancelAnimationFrame(id);
  }, [ready, gone]);
  useEffect(() => {
    const el = video.current!;
    return () => {
      el.pause();
      el.removeAttribute('src');
      el.load();
    };
  }, []);
  const next = () => {
    if (want.current === null) return;
    video.current!.currentTime = want.current;
    want.current = null;
  };
  return (
    <video ref={video} className="prompt-live" src={src} muted loop playsInline autoPlay preload="auto" tabIndex={-1} aria-hidden="true"
      data-on={(ready && !gone) || undefined} onPlaying={() => setReady(true)} onLoadedMetadata={next} onSeeked={next} onError={onLost} />
  );
}
