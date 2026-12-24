// 放大看的一张（图片页第 01 张）：从墙上那一格长出来、缩回那一格、换张时进来和让开；开着时窗口、侧栏变了跟着变大小。
// - 先用墙上画着的那一份顶着，原件解好码再换上，中间不空、不闪。动图的原件自己会动。
// - 长截图在块里往下滚，特别扁的往右划；缩回去时先滚回开头（滑过去，不跳）。
// - 往回缩的那半秒里墙滚动了、侧栏展开了，跟着一起挪，落下来正好在那一格上。
// - 原件丢了、坏了：备份里有就画替换图和「从备份恢复」（和图文的详情同一套）；没有就还看着小图，下面写一句。
import { useEffect, useLayoutEffect, useRef, useState } from 'react';
import { localOriginal, type Item, type Shell } from '../../bridge';
import { photoSpot, type PhotoSpot } from '../../item-list';
import { photoKind, type Rect } from '../../long-list';
import { holdBackup } from '../../media-files';
import { lostLabel, restoreAction, useNote } from '../../note-detail';
import { localLostLabel, Picture, tokenMs, tokenPx, tokenText } from '../../parts';
import { boxStyle, comeIn, fade, fly, flying, makeWay, relative, seen, stop, viewStyle, type Parts, type Place } from './flight';
import type { Layer } from './layers';
import { openBox, type OpenBox } from './openBox';

export interface PhotoBigProps {
  shell: Shell;
  layer: Layer<Item>;
  /** 能用的那块地方；关上以后用不着，是 null */
  area: Rect | null;
  /** 放图的那一层：位置照它量 */
  root: () => HTMLElement;
  onGone(): void;
}

export function PhotoBig({ shell, layer, area, root, onGone }: PhotoBigProps) {
  const { item, role, enter, dir } = layer;
  const image = item.media?.[0];
  const box = useRef<HTMLDivElement>(null);
  const view = useRef<HTMLDivElement>(null);
  // 不知道原图多大的：装好了照它自己的
  const [own, setOwn] = useState({ w: image?.width ?? 0, h: image?.height ?? 0 });
  const kept = useRef<OpenBox | null>(null);
  if (area && role === 'on') kept.current = openBox(own, area);
  const place = kept.current!;
  const where = JSON.stringify(place);

  const before = useRef<{ role: Layer<Item>['role']; place: OpenBox } | null>(null);
  const homing = useRef<(() => void) | null>(null);
  useLayoutEffect(() => {
    const parts: Parts = { box: box.current!, view: view.current! };
    const was = before.current;
    before.current = { role, place };
    const rest: Place = { ...place, r: tokenPx('--r-block') };
    if (!was) {
      const spot = enter === 'grow' ? photoSpot(item.id) : null;
      if (spot) {
        void fly(parts, spotPlace(spot, root()), rest);
        settleZoom(parts.view, spot.zoom);
      } else if (enter === 'turn') comeIn(parts, place, dir);
      else if (enter !== 'cut') void fade(parts, 1);
    } else if (was.role !== role) {
      homing.current?.();
      homing.current = null;
      if (role === 'home') homing.current = goHome(parts, item.id, root(), onGone);
      else if (role === 'out') void makeWay(parts, root(), dir).then(onGone);
      else void fly(parts, seen(parts, root()), rest);
    } else if (role === 'on' && JSON.stringify(was.place) !== where) {
      if (parts.box.closest('[data-resizing]')) stop(parts);
      else void fly(parts, flying(parts) ? seen(parts, root()) : { ...was.place, r: rest.r }, rest);
    }
  }, [role, where]);
  useEffect(() => () => homing.current?.(), []);

  const state = useNote(shell, item.id);
  const note = state.phase === 'ready' ? state.note : null;
  const backup = note?.backup ?? null;
  useEffect(() => holdBackup(item.id, backup), [item.id, backup]);
  useEffect(() => () => holdBackup(item.id, null), [item.id]);

  const [low] = useState(() => photoSpot(item.id)?.src ?? image?.thumb ?? null);
  const src = note?.images[0]?.src ?? localOriginal(image?.thumb ?? null);
  const sharp = useSharp(src, enter === 'cut', backup === null);
  const restore = { item: item.id, backup };
  const action = restoreAction(restore, {});
  const lost = sharp.phase === 'failed' ? lostLabel('image', { src, state: 'done' }, action !== null, backup?.damaged) : undefined;
  return (
    <div
      ref={box}
      className="photo-big"
      data-role={role}
      data-kind={photoKind(own)}
      data-along={place.along}
      data-sharp={sharp.phase === 'ready' || undefined}
      style={boxStyle(place)}
    >
      <div ref={view} className="photo-view" style={viewStyle(place.inner)}>
        <div className="photo-pic" style={{ aspectRatio: own.w > 0 && own.h > 0 ? `${own.w} / ${own.h}` : undefined }}>
          {low && <img className="photo-low" src={low} alt="" decoding="sync" draggable={false} />}
          {sharp.src && (
            <img
              key={sharp.key}
              className="photo-sharp"
              src={sharp.src}
              alt={item.lead}
              decoding="sync"
              draggable={false}
              onLoad={(event) => {
                const img = event.currentTarget;
                if (own.w <= 0 || own.h <= 0) setOwn({ w: img.naturalWidth, h: img.naturalHeight });
                sharp.loaded(img);
              }}
              onError={sharp.failed}
            />
          )}
        </div>
      </div>
      {lost !== undefined ? (
        // 点「从备份恢复」不算点图
        <span className="photo-lost" onClick={(event) => event.stopPropagation()}>
          <Picture src={null} lostLabel={lost} action={action} edge={false} />
        </span>
      ) : (
        sharp.phase === 'failed' && <span className="photo-gone card-tag">{localLostLabel(backup?.damaged)}</span>
      )}
    </div>
  );
}

const spotPlace = (spot: PhotoSpot, layer: HTMLElement): Place => ({
  ...relative(spot.box, layer.getBoundingClientRect()),
  r: spot.radius,
  ...(spot.inner ? { inner: relative(spot.inner, spot.box) } : {}),
});

const slow = () => ({ duration: tokenMs('--t-layout'), easing: tokenText('--ease-layout') });
const picOf = (view: HTMLElement) => view.firstElementChild as HTMLElement;

/** 鼠标指着的那一格图轻轻放大了一点：长大时从那么大起，不先缩一下 */
function settleZoom(view: HTMLElement, zoom: number) {
  if (zoom !== 1) picOf(view).animate([{ scale: String(zoom) }, { scale: '1' }], slow());
}

/** 缩回墙上那一格；回一个半路作废的。墙可能这一下才滚到、那一格还没画出来，等一两帧 */
function goHome(parts: Parts, id: number, layer: HTMLElement, gone: () => void): () => void {
  let alive = true;
  const land = (tries: number) => {
    if (!alive) return;
    const spot = photoSpot(id);
    if (!spot) return void (tries > 0 ? requestAnimationFrame(() => land(tries - 1)) : fade(parts, 0).then(gone));
    const { view, box } = parts;
    const [x, y] = [view.scrollLeft, view.scrollTop];
    if (x || y) {
      view.scrollTo({ left: 0, top: 0, behavior: 'instant' });
      picOf(view).animate([{ translate: `${-x}px ${-y}px` }, { translate: '0 0' }], slow());
    }
    const target = spotPlace(spot, layer);
    const follow = () => {
      if (!alive) return;
      const now = photoSpot(id);
      if (now) {
        const { x, y } = relative(now.box, layer.getBoundingClientRect());
        box.style.translate = `${x - target.x}px ${y - target.y}px`;
      }
      requestAnimationFrame(follow);
    };
    requestAnimationFrame(follow);
    void fly(parts, seen(parts, layer), target, true).then(gone);
  };
  land(2);
  return () => {
    alive = false;
    parts.box.style.removeProperty('translate');
  };
}

/** 原件：装好、解好码了才换上。hold：按住方向键连着翻时先不去要，停下来才要；again：从备份恢复回来了再要一次 */
function useSharp(src: string | null, hold: boolean, again: boolean) {
  const [asked, setAsked] = useState(!hold);
  useEffect(() => {
    if (asked) return;
    const timer = setTimeout(() => setAsked(true), tokenMs('--t-swap'));
    return () => clearTimeout(timer);
  }, [asked]);
  const key = `${src}|${again}`;
  const [state, setState] = useState<{ key: string; phase: 'ready' | 'failed' } | null>(null);
  const phase = state?.key === key ? state.phase : 'loading';
  return {
    key,
    src: asked ? src : null,
    phase,
    failed: () => setState({ key, phase: 'failed' }),
    loaded: (img: HTMLImageElement) => {
      const ready = () => setState({ key, phase: 'ready' });
      // 有的格式解码那一步会报错、画还是画得出：装好了就算
      img.decode().then(ready, ready);
    },
  };
}
