// 视频播放器（待定第 26 张）：用 Video.js 10 做底子（放、拖进度、音量、全屏、鼠标不动自己收起都是它的），样子是 himind 的：
// 没开始放时是封面、正中一颗播放按钮、左下角时长；放起来以后底下浮一条深色玻璃的控制栏，鼠标移开或两秒不动就收起，正在用（HoldControls）、停着的时候一直在。
// 点画面停、放，双击全屏；详情里焦点在视频上时空格停放、←→ 退进 5 秒、↑↓ 音量、M 静音、F 全屏。
// 没开始放时鼠标移上来，右下角也浮出「⋯」（不用先放起来就能下载）。
// 喇叭：指着时上面竖着浮出音量条。「⋯」：深色玻璃的菜单浮在控制栏上面，播放速度、清晰度在一行里直接挑，下面是下载这些；在下、没下成的那一句写在控制栏上面，跟着控制栏一起收起。
// 同一时间只放一个（onlyOne）。画面窄时（列表里两张并排）收掉时间和喇叭，静音改在「⋯」里。
import { BufferingIndicator, Container, Controls, createPlayer, FullscreenButton, Gesture, Hotkey, MuteButton, PlayButton, Time, TimeSlider, VolumeSlider } from '@videojs/react';
import { Video, videoFeatures } from '@videojs/react/video';
import { useEffect, useLayoutEffect, useRef, useState, type CSSProperties, type MouseEvent, type ReactNode, type RefObject, type VideoHTMLAttributes } from 'react';
import { Icon } from '../../icons';
import { openMenu, tokenPx, type MenuEntry } from '../../parts';
import { clockText } from '../../shared';
import { HoldControls } from './HoldControls';
import { startedPlaying, stoppedPlaying } from './onlyOne';
import './player.css';

const { Player } = createPlayer({ features: videoFeatures });
const RATES = [0.5, 1, 2];
const rateName = (rate: number) => (rate === 1 ? '正常' : `${rate} 倍`);

export interface VideoPlayerProps {
  src: string;
  /** 第一次从第几秒放（搜索结果点开的） */
  startAt?: number | null;
  /** 没开始放时露的封面 */
  poster?: ReactNode;
  /** 没开始放时点哪里放起来：anywhere 整个画面（详情），button 只有正中那颗，点别处交给外面（列表里打开详情） */
  from?: 'anywhere' | 'button';
  /** 读屏念的名字 */
  label?: string;
  /** 在下、没下成那一句 */
  note?: string | null;
  /** 「⋯」里播放速度以外的几项（清晰度、下载）：直接挑的排在播放速度下面，别的隔一条线 */
  menu?(): readonly MenuEntry[];
  /** 要拿到 <video> 的（跳到几秒、换地址时记住放到哪） */
  video?: RefObject<HTMLVideoElement | null>;
  events?: Pick<VideoHTMLAttributes<HTMLVideoElement>, 'onError' | 'onPlay' | 'onPause' | 'onLoadedMetadata'>;
  onContextMenu?(event: MouseEvent<HTMLElement>): void;
  /** 视频/ 里的文件名：文字稿的时间线照它找到这个播放器（playFrom） */
  file?: string;
  /** 一画出来就放（列表里点了播放才画它） */
  autoPlay?: boolean;
}

export function VideoPlayer({ src, startAt = null, poster, from = 'anywhere', label = '视频', note, menu, video: outside, events, onContextMenu, file, autoPlay = false }: VideoPlayerProps) {
  const own = useRef<HTMLVideoElement>(null);
  const video = outside ?? own;
  // 放起来过：封面和正中的按钮收走，换成控制栏
  const [started, setStarted] = useState(autoPlay);
  const [length, setLength] = useState<number | null>(null);
  useEffect(() => {
    const el = video.current;
    return () => {
      if (el) stoppedPlaying(el);
    };
  }, [video]);
  // 换地址（换清晰度、下好了换本机那份）：接着从放到的地方放，正放着的接着放，倍速照旧
  const last = useRef({ at: startAt ?? 0, playing: false, rate: 1 });
  const resume = useRef<typeof last.current | null>(startAt ? { ...last.current } : null);
  const was = useRef(src);
  useLayoutEffect(() => {
    if (was.current === src) return;
    was.current = src;
    resume.current = { ...last.current };
  }, [src]);
  const remember = ({ currentTarget: el }: { currentTarget: HTMLVideoElement }) => {
    if (!resume.current) last.current = { at: el.currentTime, playing: !el.paused, rate: el.playbackRate };
  };
  // 画面多宽：窄过 player-narrow 的收掉时间和喇叭；画面的比例和这一格差两个像素以上的，两边（上下）垫黑
  const box = useRef<HTMLDivElement>(null);
  const bar = useRef<HTMLDivElement>(null);
  const [narrow, setNarrow] = useState(false);
  const [bars, setBars] = useState(false);
  const measure = () => {
    const { clientWidth: w = 0, clientHeight: h = 0 } = box.current ?? {};
    const { videoWidth, videoHeight } = video.current ?? { videoWidth: 0, videoHeight: 0 };
    setNarrow(w > 0 && w < tokenPx('--player-narrow'));
    setBars(videoWidth > 0 && videoHeight > 0 && Math.abs(w / h - videoWidth / videoHeight) * h > 2);
  };
  useLayoutEffect(() => {
    const el = box.current;
    if (!el) return;
    const resized = new ResizeObserver(measure);
    resized.observe(el);
    measure();
    return () => resized.disconnect();
  }, []);
  const play = () => void video.current?.play().catch(() => {});
  const more = (at: HTMLElement) => {
    const el = video.current;
    const rate = el?.playbackRate ?? 1;
    const speed: MenuEntry = {
      kind: 'choices', label: '播放速度',
      options: RATES.map((one) => ({
        label: rateName(one), checked: one === rate,
        onSelect: () => {
          if (el) el.playbackRate = one;
        },
      })),
    };
    const extra = menu?.() ?? [];
    const rows: MenuEntry[] = extra.filter((one) => one.kind !== 'choices');
    // 窄的没有喇叭：静音放进来
    if (narrow && started && el) rows.unshift({ label: el.muted ? '取消静音' : '静音', onSelect: () => (el.muted = !el.muted) });
    openMenu(at, [speed, ...extra.filter((one) => one.kind === 'choices'), ...(rows.length ? ([{ kind: 'separator' }, ...rows] as MenuEntry[]) : [])], {
      tone: 'dark',
      above: at.closest<HTMLElement>('.player-bar') ?? at,
    });
  };
  return (
    <Player>
      <Container ref={box} className="player" data-narrow={narrow || undefined} data-bars={bars || undefined} data-started={started || undefined} data-no-drag={started ? '' : undefined} data-keys={from === 'anywhere' && started ? '' : undefined} aria-label={label} onContextMenu={onContextMenu} onClick={(event) => started && event.stopPropagation()}>
        <Video
          ref={video}
          className="player-video"
          src={src}
          playsInline
          autoPlay={autoPlay}
          data-video-file={file}
          preload="metadata"
          fallback={null}
          aria-label={label}
          {...events}
          onLoadedMetadata={(event) => {
            measure();
            setLength(Number.isFinite(event.currentTarget.duration) ? event.currentTarget.duration : null);
            const el = event.currentTarget;
            const back = resume.current;
            resume.current = null;
            if (back) {
              el.currentTime = back.at;
              el.playbackRate = back.rate;
              if (back.playing) void el.play().catch(() => {});
            }
            events?.onLoadedMetadata?.(event);
          }}
          onTimeUpdate={remember}
          onSeeked={remember}
          onRateChange={remember}
          onPlay={(event) => {
            remember(event);
            setStarted(true);
            startedPlaying(event.currentTarget);
            events?.onPlay?.(event);
          }}
          onPause={(event) => {
            remember(event);
            stoppedPlaying(event.currentTarget);
            events?.onPause?.(event);
          }}
        />
        {!started && (
          <>
            <div className="player-poster">{poster}</div>
            <button
              type="button"
              className="player-start part-focus"
              data-cover={from === 'anywhere' || undefined}
              aria-label="播放"
              onClick={(event) => {
                event.stopPropagation();
                play();
                // 键盘接着归播放器（空格停、放），不然空格会关掉详情
                if (from === 'anywhere') box.current?.focus({ preventScroll: true });
              }}
            >
              <span className="player-start-mark">
                <Icon name="play" size="lg" />
              </span>
            </button>
            {(note || length !== null) && (
              <span className="player-duration" role={note ? 'status' : undefined} title={note ?? undefined}>
                {note ?? (length === null ? null : clockText(length))}
              </span>
            )}
            {menu && (
              <button
                type="button"
                className="player-cover-more part-focus"
                aria-label="更多"
                aria-haspopup="menu"
                onClick={(event) => {
                  event.stopPropagation();
                  more(event.currentTarget);
                }}
              >
                <Icon name="more" size="md" />
              </button>
            )}
          </>
        )}
        {started && (
          <>
            <BufferingIndicator className="player-waiting" />
            <Gesture type="tap" action="togglePaused" pointer="mouse" />
            <Gesture type="doubletap" action="toggleFullscreen" pointer="mouse" />
            <Controls.Root>
              <Controls.Content className="player-controls">
                {note && (
                  <span className="player-note" role="status" title={note}>
                    {note}
                  </span>
                )}
                <Controls.Group ref={bar} className="player-bar" aria-label="播放控制" style={{ '--digits': length === null ? 0 : clockText(length).length } as CSSProperties}>
                  <PlayButton className="player-btn" label={(state) => (state.paused ? '播放' : '暂停')} render={(props, state) => <button {...props}><Icon name={state.paused ? 'play' : 'pause'} size="md" /></button>} />
                  <Time.Value type="current" className="player-time" />
                  <TimeSlider.Root className="player-slider" label="播放进度">
                    <TimeSlider.Track className="player-track">
                      <TimeSlider.Buffer className="player-buffer" />
                      <TimeSlider.Fill className="player-fill" />
                    </TimeSlider.Track>
                    <TimeSlider.Thumb className="player-thumb" />
                    <TimeSlider.Preview className="player-preview">
                      <TimeSlider.Value type="pointer" />
                    </TimeSlider.Preview>
                  </TimeSlider.Root>
                  <Time.Value type="duration" className="player-time player-total" />
                  <div className="player-volume">
                    <MuteButton className="player-btn" label={(state) => (state.muted ? '取消静音' : '静音')} render={(props, state) => <button {...props}><Icon name={state.muted ? 'volumeOff' : 'volume'} size="md" /></button>} />
                    <div className="player-volume-pop">
                      <div className="player-volume-box">
                        <VolumeSlider.Root orientation="vertical" className="player-volume-slider" label="音量">
                          <VolumeSlider.Track className="player-track">
                            <VolumeSlider.Fill className="player-fill" />
                          </VolumeSlider.Track>
                          <VolumeSlider.Thumb className="player-thumb" />
                        </VolumeSlider.Root>
                      </div>
                    </div>
                  </div>
                  <button type="button" className="player-btn player-more" aria-label="更多" aria-haspopup="menu" onClick={(event) => more(event.currentTarget)}>
                    <Icon name="more" size="md" />
                  </button>
                  <FullscreenButton className="player-btn" label={(state) => (state.fullscreen ? '退出全屏' : '全屏')} render={(props, state) => <button {...props}><Icon name={state.fullscreen ? 'shrink' : 'expand'} size="md" /></button>} />
                </Controls.Group>
              </Controls.Content>
            </Controls.Root>
            <HoldControls bar={bar} />
            {/* 列表里不接键盘：↑↓、空格照旧归列表 */}
            {from === 'anywhere' && (
              <>
                <Hotkey keys="Space" action="togglePaused" />
                <Hotkey keys="ArrowLeft" action="seekStep" value={-5} />
                <Hotkey keys="ArrowRight" action="seekStep" value={5} />
                <Hotkey keys="ArrowUp" action="volumeStep" value={0.05} />
                <Hotkey keys="ArrowDown" action="volumeStep" value={-0.05} />
                <Hotkey keys="m" action="toggleMuted" />
                <Hotkey keys="f" action="toggleFullscreen" />
              </>
            )}
          </>
        )}
      </Container>
    </Player>
  );
}
