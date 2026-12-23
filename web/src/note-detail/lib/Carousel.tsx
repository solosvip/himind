// 图文详情里的图片轮播（小红书、Instagram，第 1 段第 32 张工单，照新原型 图文.js 的 carousel）：一张一张横着排，← → 键、两边的箭头、
// 两指轻扫换一张（一次划动只换一张，和看大图共用 shared 的 oneSwipe；惯性里手指又划一下马上算下一次）。到头停住、不绕回，那一边的箭头藏起来；
// 指针在图上时横着划一律算翻图，单图、到头也不漏给窗口去返回前进（data-swipe="own"）。右上角「2/5」，下面一排小点（各平台的颜色）。
// 图那一块的形状照外面给的比例（ratio）：Reddit 帖子里照第一张（最高是方的，最扁 4:3），后面比例差得多的整张放进去、露出浅灰底，不裁；
// 图文的详情（follow，待定第 182 张）外面照眼下这张给，宽不变、高跟着每一张，张张画满，翻页时框跟着变高变矮（onShow 告诉外面翻到了第几张）。点一张看大图，
// 右键多「看大图」「存原尺寸图片」（待定第 48 张，详情那一层出这一条的菜单，这两项在最前面）。
// 一张一格：图下面铺一颗看不见的「查看大图」按钮（和推文详情一样），打不开的图盖替换图，只在备份里的字下面一颗「从备份恢复」，
// 盖在那颗按钮上面点得到（待定第 163 张）；右键、看大图里照这张的文件名多「从备份恢复」「下载图片」「删除已下载的图片」。
// 实况图（小红书这条线第 07 张）左上角多一颗「实况」标，停上去、点一下放会动的那一段（LivePhoto）。
import { useEffect, useRef, useState } from 'react';
import type { NoteImage, Shell } from '../../bridge';
import { Icon } from '../../icons';
import { addContextEntries, isComposing, layerOpen, Picture, tokenMs, tokenText } from '../../parts';
import { oneSwipe } from '../../shared';
import { imageEntries, viewImages, viewerOpen, type ViewImage } from '../../viewer';
import { LivePhoto } from './LivePhoto';
import { fromSite, lostLabel, restoreAction, type NoteRestore } from './noteLost';

/** 横着累计划多远算换一张 */
const SWIPE_PX = 60;

export interface CarouselProps {
  images: readonly NoteImage[];
  /** 图那一块的比例（宽 / 高） */
  ratio: number;
  /** 框跟着每一张变（图文的详情）：张张画满，不放进去露灰底 */
  follow?: boolean;
  /** 翻到了第几张（从 0 数） */
  onShow?(index: number): void;
  /** 看大图里存图时叫什么 */
  names: readonly string[];
  /** 翻页点用哪个平台的颜色 */
  tone: string;
  /** 右键「存原尺寸图片」经外框存 */
  shell: Shell;
  /** 开着的是哪一条、只在备份里的那几张 */
  restore: NoteRestore;
}

export function Carousel({ images, ratio, follow = false, onShow, names, tone, shell, restore }: CarouselProps) {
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
    if (el && !matchMedia('(prefers-reduced-motion: reduce)').matches)
      el.animate([{ transform: `translateX(${-was * 100}%)` }, { transform: `translateX(${-next * 100}%)` }], { duration: tokenMs('--dur-layout'), easing: tokenText('--ease-layout') });
  };
  const go = useRef(goTo);
  go.current = goTo;

  // 两指轻扫：一次只换一张；指针在图上时横着划一律吞掉
  useEffect(() => {
    const el = frame.current;
    if (!el) return;
    const swipe = oneSwipe<{ acc: number }>({
      restartDuringMomentum: true,
      cooldownAfterEnd: 0,
      beginGesture: () => ({ acc: 0 }),
      onStart: (cur, _event, again) => {
        if (again) cur.acc = 0;
      },
      onWheel: (cur, event, mark) => {
        event.preventDefault();
        if (mark.used()) return;
        cur.acc += event.deltaX;
        if (Math.abs(cur.acc) > SWIPE_PX) {
          go.current(atRef.current + Math.sign(cur.acc));
          mark.use();
        }
      },
    });
    const onWheel = (event: WheelEvent) => {
      if (event.ctrlKey || Math.abs(event.deltaX) <= Math.abs(event.deltaY)) return;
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
      if (layerOpen() || viewerOpen()) return;
      event.preventDefault();
      go.current(atRef.current + (event.key === 'ArrowRight' ? 1 : -1));
    };
    window.addEventListener('keydown', onKey);
    return () => window.removeEventListener('keydown', onKey);
  }, []);

  const list = (): ViewImage[] =>
    images.map((one, i) => ({
      src: one.src,
      width: one.width,
      height: one.height,
      name: names[i] ?? '',
      ...(fromSite(one.src) ? { remote: true } : {}),
      ...(one.file ? { file: { item: restore.item, name: one.file, state: one.state } } : {}),
      ...(restore.backup?.original ? { original: restore.item } : {}),
    }));
  const view = (k: number, from: HTMLElement) => viewImages(list(), k, from);

  return (
    <div className="note-media" data-tone={tone}>
      <div ref={frame} className="note-frame" data-swipe="own" data-first={at === 0 || undefined} data-last={at === n - 1 || undefined}>
        <div ref={track} className="note-track" style={{ transform: `translateX(${-at * 100}%)` }}>
          {images.map((one, k) => {
            const own = one.width / one.height;
            const action = restoreAction(restore, { image: one.file });
            return (
              <div key={k} className="note-slide">
                <Picture
                  src={one.src}
                  edge={false}
                  lostLabel={lostLabel('image', one, action !== null, restore.backup?.damaged)}
                  action={action}
                  data-fit={!follow && Math.abs(own - ratio) / ratio > 0.08 ? 'contain' : undefined}
                />
                <button
                  type="button"
                  className="note-zoom part-focus"
                  aria-label={n > 1 ? `查看大图（第 ${k + 1} 张）` : '查看大图'}
                  tabIndex={k === at ? 0 : -1}
                  onClick={(event) => view(k, event.currentTarget)}
                  onContextMenu={(event) => addContextEntries(event, imageEntries(shell, { images: list(), index: k }, event.currentTarget))}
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
