// 图文详情里的图片轮播（小红书、Instagram，第 1 段第 32 张工单，照新原型 图文.js 的 carousel）：一张一张横着排，← → 键、两边的箭头、
// 两指轻扫换一张（一次划动只换一张，和看大图共用 shared 的 flipSwipe）。到头停住、不绕回，那一边的箭头藏起来；
// 指针在图上时横着划一律算翻图，单图、到头也不漏给窗口去返回前进（data-swipe="own"）。右上角「2/5」，下面一排小点（各平台的颜色）。
// 图那一块的形状照外面给的比例（ratio）：Reddit 帖子里照第一张（最高是方的，最扁 4:3），后面比例差得多的整张放进去、露出浅灰底，不裁；
// 图文的详情（follow，待定第 182 张）外面照眼下这张给，宽不变、高跟着每一张，张张画满，翻页时框跟着变高变矮（onShow 告诉外面翻到了第几张）。点一张看大图，
// 右键多「看大图」「存原尺寸图片」（待定第 48 张，详情那一层出这一条的菜单，这两项在最前面）。
// 一张一格：图下面铺一颗看不见的「查看大图」按钮（和推文详情一样），打不开的图盖替换图，只在备份里的字下面一颗「从备份恢复」，
// 盖在那颗按钮上面点得到（待定第 163 张）；右键、看大图里照这张的文件名多「从备份恢复」「下载图片」「删除已下载的图片」。
// 实况图（小红书这条线第 07 张）左上角多一颗「实况」标，停上去、点一下放会动的那一段（LivePhoto）。
// 夹着视频的（Instagram这条线第 03 张）：那一格是播放器（SlideVideo），翻走就停；看大图只翻图，跳过视频。
// 视频放起来以后焦点在它上面，← → 归它退进 5 秒（和别处的视频一样）；翻页用箭头、两指轻扫，或者先点一下别处。
// 点文字稿里的时间要翻到那段视频（第 07 张）：外面拿着 flip，叫它翻到第几张。
import { useCallback, useEffect, useImperativeHandle, useRef, useState, type RefObject } from 'react';
import type { NoteImage, Shell } from '../../bridge';
import { Icon } from '../../icons';
import { addContextEntries, isComposing, layerOpen, Picture, reducedMotion, tokenMs, tokenText } from '../../parts';
import { useShownPicture } from '../../picture-text';
import { flipSwipe } from '../../shared';
import { imageEntries, viewImages, viewerOpen } from '../../viewer';
import { LivePhoto } from './LivePhoto';
import { imageSrc, lostLabel, restoreAction, viewImage, type NoteRestore } from './noteLost';
import { SlideVideo } from './SlideVideo';

/** 放起来的视频自己接着的键（player 的 data-keys，和 app 的 listKeys.ts 认的是同一个） */
const PLAYING = '.player[data-keys]';

export interface CarouselProps {
  images: readonly NoteImage[];
  /** 图那一块的比例（宽 / 高） */
  ratio: number;
  /** 框跟着每一张变（图文的详情）：张张画满，不放进去露灰底 */
  follow?: boolean;
  /** 翻到了第几张（从 0 数） */
  onShow?(index: number): void;
  /** 看大图里存图、导出那一段视频时叫什么 */
  names: readonly string[];
  /** 翻页点用哪个平台的颜色 */
  tone: string;
  /** 右键「存原尺寸图片」经外框存 */
  shell: Shell;
  /** 开着的是哪一条、只在备份里的那几张 */
  restore: NoteRestore;
  /** 外面叫它翻到第几张（从 0 数） */
  flip?: RefObject<Flip | null>;
}

export type Flip = (index: number) => void;

export function Carousel({ images, ratio, follow = false, onShow, names, tone, shell, restore, flip }: CarouselProps) {
  const [at, setAt] = useState(0);
  const track = useRef<HTMLDivElement>(null);
  const frame = useRef<HTMLDivElement>(null);
  const atRef = useRef(at);
  const n = images.length;

  const goTo = (to: number) => {
    const was = atRef.current;
    const next = Math.max(0, Math.min(n - 1, to));
    if (next === was) return;
    atRef.current = next;
    setAt(next);
    onShow?.(next);
    const el = track.current;
    if (!el || reducedMotion()) return;
    // 上一张还没滑完又翻：从眼前看得见的位置接着滑
    const seen = new DOMMatrix(getComputedStyle(el).transform).m41;
    const slid = [{ transform: `translateX(${seen}px)` }, { transform: `translateX(${-next * 100}%)` }];
    el.animate(slid, { duration: tokenMs('--t-layout'), easing: tokenText('--ease-layout') });
  };
  const go = useRef(goTo);
  go.current = goTo;
  useImperativeHandle(flip, () => (index: number) => go.current(index), []);
  // 「图片文字」里点了一张的小图：翻到它
  const box = useRef<HTMLDivElement>(null);
  useShownPicture(box, useCallback((picture) => go.current([...track.current!.children].findIndex((slide) => slide.contains(picture))), []));

  // 两指轻扫：一次只换一张；指针在图上时横着划一律吞掉
  useEffect(() => {
    const el = frame.current;
    if (!el) return;
    const swipe = flipSwipe((dir) => go.current(atRef.current + dir));
    const onWheel = (event: WheelEvent) => {
      if (event.ctrlKey || Math.abs(event.deltaX) <= Math.abs(event.deltaY)) return;
      event.preventDefault();
      swipe(event);
    };
    el.addEventListener('wheel', onWheel, { passive: false });
    return () => el.removeEventListener('wheel', onWheel);
  }, []);

  // ← →：详情开着这一条时换图（打字、菜单和看大图开着时不管）
  useEffect(() => {
    const onKey = (event: KeyboardEvent) => {
      if (event.metaKey || event.ctrlKey || event.altKey || event.shiftKey || isComposing(event)) return;
      if (event.key !== 'ArrowLeft' && event.key !== 'ArrowRight') return;
      if (event.target instanceof Element && event.target.closest('input, textarea, select, [contenteditable]:not([contenteditable="false"])')) return;
      if (document.fullscreenElement || (event.target instanceof Element && event.target.closest(PLAYING))) return;
      if (layerOpen() || viewerOpen()) return;
      event.preventDefault();
      go.current(atRef.current + (event.key === 'ArrowRight' ? 1 : -1));
    };
    window.addEventListener('keydown', onKey);
    return () => window.removeEventListener('keydown', onKey);
  }, []);

  // 看大图里只有图：第几张要跳过前面的视频数
  const list = () => images.flatMap((one, i) => (one.video ? [] : [viewImage(one, names[i] ?? '', restore)]));
  const place = (k: number) => images.slice(0, k).filter((one) => !one.video).length;
  const view = (k: number, from: HTMLElement) => viewImages(list(), place(k), from);

  return (
    <div ref={box} className="note-media" data-flips="" data-tone={tone} data-video={images[at]?.video ? '' : undefined}>
      <div ref={frame} className="note-frame" data-swipe="own" data-first={at === 0 || undefined} data-last={at === n - 1 || undefined}>
        <div ref={track} className="note-track" style={{ transform: `translateX(${-at * 100}%)` }}>
          {images.map((one, k) => {
            if (one.video) {
              const box = { shell, item: restore.item, video: one.video, cover: one, tone, name: names[k] ?? '', restore };
              return (
                <div key={k} className="note-slide">
                  <SlideVideo {...box} shown={k === at} label={`视频（第 ${k + 1} 张）`} />
                </div>
              );
            }
            const own = one.width / one.height;
            const action = restoreAction(restore, { image: one.file });
            return (
              <div key={k} className="note-slide">
                <Picture
                  src={imageSrc(one, restore)}
                  edge={false}
                  lostLabel={lostLabel('image', one, action !== null, restore)}
                  action={action}
                  data-picture={one.file ?? undefined}
                  data-fit={!follow && Math.abs(own - ratio) / ratio > 0.08 ? 'contain' : undefined}
                />
                <button
                  type="button"
                  className="note-zoom part-focus"
                  aria-label={n > 1 ? `查看大图（第 ${k + 1} 张）` : '查看大图'}
                  tabIndex={k === at ? 0 : -1}
                  onClick={(event) => view(k, event.currentTarget)}
                  onContextMenu={(event) => addContextEntries(event, imageEntries(shell, { images: list(), index: place(k) }, event.currentTarget))}
                />
                {one.live && <LivePhoto live={one.live} shown={k === at} />}
              </div>
            );
          })}
        </div>
        {n > 1 && (
          <>
            <span className="note-count">
              {at + 1}/{n}
            </span>
            <button type="button" className="note-nav" data-side="left" aria-label="上一张" data-tip="上一张" data-tip-key="←" tabIndex={-1} onClick={() => goTo(at - 1)}>
              <Icon name="back" size="lg" />
            </button>
            <button type="button" className="note-nav" data-side="right" aria-label="下一张" data-tip="下一张" data-tip-key="→" tabIndex={-1} onClick={() => goTo(at + 1)}>
              <Icon name="forward" size="lg" />
            </button>
          </>
        )}
      </div>
      {n > 1 && (
        <div className="note-dots" aria-hidden="true">
          {images.map((_, k) => (
            <i key={k} data-on={k === at || undefined} />
          ))}
        </div>
      )}
    </div>
  );
}
