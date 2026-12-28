// 展开的那块左边：画面，底下那条胶片就是进度条（拖着走、点哪去哪、方向键一秒一秒走），再底下播放、几分几秒、声音。
// 放到哪一截，那一截亮着，别的退一点；右边的字跟着走（UnfoldFilm）。那条白线、几分几秒每一帧直接改元素，放到哪一截才用 React 的状态。
// 默认不出声，开过一次后面的也开着。片子还没跳到那一秒，先垫着最近的那一格画面，接得上从墙上飞过来的那一下。
import { useEffect, useLayoutEffect, useMemo, useRef, useState, type KeyboardEvent, type PointerEvent, type ReactNode, type RefObject } from 'react';
import type { Prompt } from '../../bridge';
import { reducedMotion, RowButton } from '../../parts';
import { clockText } from '../../shared';
import { useKeyText } from '../../shortcuts';
import type { Clip } from './filmClip';
import { cutsOf } from './filmCuts';
import { frameAt, oneLine, partAt, shotsFor, spotAt, timeIn } from './filmRows';
import { filmSpace } from './sizes';
import type { FilmSizes } from './unfoldSizes';
import './loupe.css';
import './filmPlayer.css';

export interface PlayerHandle {
  /** 去第几秒，接着放 */
  go(seconds: number): void;
  toggle(): void;
}

export interface FilmPlayerProps {
  prompt: Prompt;
  clip: Clip;
  sizes: FilmSizes;
  /** 从第几秒放起 */
  start: number;
  /** 摆好就放；一打开这一页它就开着的，等人点 */
  auto: boolean;
  /** 正在收：停下来 */
  gone: boolean;
  /** 放到第几段字；这几秒字里没写的是 null */
  onBeat(beat: number | null): void;
  /** 放到第几秒，每一帧说一次 */
  onTime(seconds: number): void;
  /** 动起来了（在放、拖过） */
  onLive(): void;
  handle: RefObject<PlayerHandle | null>;
  /** 几段视频换着看的那一颗 */
  children?: ReactNode;
}

/** 出不出声：开过一次，后面的也开着 */
let quiet = true;
/** 不知道多长的，先当它这么长 */
const UNKNOWN = 15;

export function FilmPlayer({ prompt, clip, sizes, start, auto, gone, onBeat, onTime, onLive, handle, children }: FilmPlayerProps) {
  const video = useRef<HTMLVideoElement>(null), line = useRef<HTMLElement>(null), clock = useRef<HTMLSpanElement>(null), track = useRef<HTMLDivElement>(null);
  const [long, setLong] = useState(clip.seconds), [paused, setPaused] = useState(true), [loud, setLoud] = useState(!quiet), key = useKeyText();
  const [phase, setPhase] = useState<'wait' | 'ready' | 'lost'>('wait'), [now, setNow] = useState(0);
  const at = useRef(start), want = useRef<number | null>(null), held = useRef(false);
  const total = long ?? UNKNOWN, still = useMemo(() => frameAt(start, clip.frames) ?? clip.cover?.src, [clip, start]);
  const strip = useMemo(() => oneLine(cutsOf(total, prompt.segments), sizes.width, filmSpace().cut), [total, prompt, sizes.width]);

  /** 放到第几秒：线走到哪、几分几秒、哪一截亮着 */
  const light = (seconds: number) => {
    at.current = seconds;
    onTime(seconds);
    line.current!.style.transform = `translateX(${spotAt([strip], seconds).x}px)`;
    const said = `${clockText(seconds)} / ${clockText(total)}`;
    if (clock.current!.textContent !== said) {
      clock.current!.textContent = said;
      track.current!.setAttribute('aria-valuenow', String(Math.floor(seconds)));
      track.current!.setAttribute('aria-valuetext', said);
    }
    const index = strip.parts.findIndex((one) => seconds < one.to), next = index < 0 ? strip.parts.length - 1 : index;
    if (next !== now) setNow(next);
  };
  useLayoutEffect(() => light(at.current), [strip]);
  useEffect(() => onBeat(strip.parts[now]?.beat ?? null), [strip, now]);

  const seek = (seconds: number) => {
    const el = video.current!;
    if (!el.readyState) return;
    if (el.seeking) want.current = seconds;
    else el.currentTime = seconds;
  };
  const play = () => {
    const el = video.current!;
    onLive();
    el.play().catch((problem: unknown) => {
      // 带着声音不许自己放：先不出声放起来
      if (!(problem instanceof DOMException) || problem.name !== 'NotAllowedError' || el.muted) return;
      el.muted = true;
      setLoud(false);
      el.play().catch(() => undefined);
    });
  };
  const go = (seconds: number) => {
    const to = Math.min(total - 0.05, Math.max(0, seconds));
    onLive();
    light(to);
    seek(to);
  };
  const toggle = () => (video.current!.paused ? play() : video.current!.pause());

  useEffect(() => {
    if (gone) return void video.current!.pause();
    const mine: PlayerHandle = { go: (seconds) => (go(seconds), play()), toggle };
    handle.current = mine;
    return () => {
      if (handle.current === mine) handle.current = null;
    };
  });
  const latest = useRef(light);
  latest.current = light;
  useEffect(() => {
    if (paused || gone) return;
    let id = requestAnimationFrame(function step() {
      const el = video.current!;
      if (!el.seeking && !held.current) latest.current(el.currentTime);
      id = requestAnimationFrame(step);
    });
    return () => cancelAnimationFrame(id);
  }, [paused, gone]);
  useEffect(() => {
    const el = video.current!;
    el.muted = quiet;
    return () => {
      el.pause();
      el.removeAttribute('src');
      el.load();
    };
  }, []);

  const drag = (event: PointerEvent<HTMLElement>) => {
    const x = event.clientX - event.currentTarget.getBoundingClientRect().left;
    go(timeIn(partAt([strip], sizes.track, 0, x, 0), x));
  };
  const onKeyDown = (event: KeyboardEvent<HTMLElement>) => {
    if (event.key === ' ') return event.preventDefault(), toggle();
    const by = { ArrowRight: 1, ArrowUp: 1, ArrowLeft: -1, ArrowDown: -1 }[event.key], to = by ? at.current + by : { Home: 0, End: total }[event.key];
    if (to === undefined) return;
    event.preventDefault();
    go(to);
  };
  const lost = phase === 'lost', each = (sizes.track * clip.width) / clip.height;
  return (
    <div className="prompt-play" style={{ width: sizes.width }}>
      <div className="prompt-screen" data-fly="" data-part="face" data-phase={phase} data-sized={clip.sized || undefined}
        style={{ width: sizes.width, height: sizes.height }}>
        {still && <img src={still} alt="" draggable={false} />}
        <video ref={video} src={clip.src!} loop playsInline preload="auto" tabIndex={-1} aria-label={prompt.title}
          onPlay={() => setPaused(false)} onPause={() => setPaused(true)} onError={() => setPhase('lost')}
          onLoadedMetadata={({ currentTarget: el }) => {
            if (Number.isFinite(el.duration) && Math.abs(el.duration - total) > 0.5) setLong(el.duration);
            el.currentTime = at.current;
            if (auto && !gone && !reducedMotion()) play();
          }}
          onSeeked={({ currentTarget: el }) => {
            setPhase('ready');
            if (want.current !== null) el.currentTime = want.current;
            want.current = null;
          }} />
        <button type="button" className="prompt-tap" aria-label={paused ? '播放' : '暂停'} tabIndex={-1} disabled={lost} onClick={toggle} />
        {lost && <span className="prompt-pill">视频无法播放</span>}
      </div>
      <div ref={track} className="prompt-track" role="slider" tabIndex={lost ? -1 : 0} aria-label="播放进度" aria-disabled={lost || undefined}
        aria-valuemin={0} aria-valuemax={Math.floor(total)} aria-valuenow={0} style={{ height: sizes.track }}
        // 用鼠标点的不要焦点：不然 ← → 变成一秒一秒走，换不了下一条
        onMouseDown={(event) => event.preventDefault()} onKeyDown={onKeyDown}
        onPointerDown={(event) => {
          if (event.button) return;
          held.current = true;
          event.currentTarget.setPointerCapture(event.pointerId);
          drag(event);
        }}
        onPointerMove={(event) => held.current && drag(event)}
        onPointerUp={() => void (held.current = false)} onPointerCancel={() => void (held.current = false)}>
        {strip.parts.map((part, index) => {
          const shots = shotsFor(part, clip.frames, each), edge = (n: number) => Math.round((part.w * n) / shots.length);
          return (
            <span key={index} className="prompt-track-cut" data-on={index === now || undefined} style={{ left: part.x, width: part.w }}>
              {shots.map((src, n) => <img key={src} src={src} alt="" draggable={false} style={{ left: edge(n), width: edge(n + 1) - edge(n) }} />)}
            </span>
          );
        })}
        <i ref={line} className="prompt-line-now" />
      </div>
      <div className="prompt-play-bar">
        <RowButton icon={paused ? 'play' : 'pause'} label={paused ? '播放' : '暂停'} shortcut={key('toggle')} iconSize="md" disabled={lost} onClick={toggle} />
        <span ref={clock} className="prompt-play-clock" />
        {!clip.here && <span className="prompt-play-note">视频未下载</span>}
        {children}
        <RowButton icon={loud ? 'volume' : 'volumeOff'} label={loud ? '静音' : '取消静音'} iconSize="md" disabled={lost}
          onClick={() => {
            quiet = loud;
            video.current!.muted = quiet;
            setLoud(!quiet);
          }} />
      </div>
    </div>
  );
}
