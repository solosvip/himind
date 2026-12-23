// 实况图（小红书这条线第 07 张，小红书、抖音图文）：轮播里这一张左上角一颗「实况」标（和右上角「2/5」同一种胶囊，前面一个实况的圈）。
// 指针停在标上就从头放会动的那一段（静音，盖在静图上面），移开退回静图；点一下（或用键盘按）从头带声音放一遍，放完退回静图。
// 系统设了「减弱动态效果」时停上去不动，点了才放。
// 放不了的（原网站拿不到了、本机文件丢了）不盖，标照旧在；翻到别的那一张时停下。没下的是网上的地址，开着详情不先去取，停上去才取。
// 会动的那一段盖在静图上、点不着（点图照旧看大图）；标在最上面。
import { useEffect, useRef, useState } from 'react';
import type { NoteLive } from '../../bridge';
import { Icon } from '../../icons';
import { fromSite } from './noteLost';
import './livePhoto.css';

export function LivePhoto({ live, shown }: { live: NoteLive; shown: boolean }) {
  const video = useRef<HTMLVideoElement>(null);
  const [playing, setPlaying] = useState(false);
  // 怎么放起来的：停上去放的移开就停，点了放的放完才停
  const by = useRef<'hover' | 'click' | null>(null);

  const stop = () => {
    by.current = null;
    video.current?.pause();
    setPlaying(false);
  };
  const play = (how: 'hover' | 'click') => {
    const v = video.current;
    // 系统设了「减弱动态效果」：停上去不自己动，点了才放
    if (!v || (how === 'hover' && matchMedia('(prefers-reduced-motion: reduce)').matches)) return;
    by.current = how;
    v.muted = how === 'hover';
    v.currentTime = 0;
    v.play().then(
      () => setPlaying(by.current !== null),
      () => stop(),
    );
  };

  useEffect(() => {
    if (!shown) stop();
  }, [shown]);

  return (
    <>
      <video
        ref={video}
        className="note-live"
        src={live.src}
        muted
        playsInline
        preload={fromSite(live.src) ? 'none' : 'auto'}
        data-on={playing || undefined}
        aria-hidden="true"
        tabIndex={-1}
        onEnded={stop}
        onError={stop}
      />
      <button
        type="button"
        className="note-live-badge part-focus"
        aria-label="播放实况"
        data-tip="播放实况"
        data-playing={playing || undefined}
        tabIndex={shown ? 0 : -1}
        onPointerEnter={() => play('hover')}
        onPointerLeave={() => by.current === 'hover' && stop()}
        onClick={() => play('click')}
      >
        <Icon name="live" size="sm" />
        实况
      </button>
    </>
  );
}
