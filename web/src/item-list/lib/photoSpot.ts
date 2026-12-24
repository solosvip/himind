// 图片墙上每一张眼下在哪（图片页第 01 张）：点开时大图从这儿长出来、收起时缩回这儿（photo-detail 模块来问）。
// 大图在外面的那段时间，墙上这一格先空着（away），不然同一张图看得见两份。
import { useLayoutEffect, useSyncExternalStore, type RefObject } from 'react';

export interface PhotoSpot {
  /** 这一格在窗口里的位置 */
  box: DOMRect;
  /** 很小的图在底里的位置；别的铺满这一格，没有 */
  inner: DOMRect | null;
  radius: number;
  /** 鼠标指着时图在框里轻轻放大了多少 */
  zoom: number;
  /** 这一格眼下画的是哪一份 */
  src: string | null;
}

const frames = new Map<number, HTMLElement>();

/** 没画在页面上的（滚远了）是 null */
export function photoSpot(id: number): PhotoSpot | null {
  const frame = frames.get(id);
  if (!frame?.isConnected) return null;
  const drawn = [...frame.querySelectorAll<HTMLImageElement>('.picture > img')].filter((img) => img.complete && img.naturalWidth > 0);
  const top = drawn.at(-1);
  return {
    box: frame.getBoundingClientRect(),
    inner: frame.dataset.kind === 'small' ? (frame.querySelector('.picture')?.getBoundingClientRect() ?? null) : null,
    radius: parseFloat(getComputedStyle(frame).borderTopLeftRadius) || 0,
    zoom: top ? new DOMMatrix(getComputedStyle(top).transform).a : 1,
    src: top?.src ?? null,
  };
}

let away: ReadonlySet<number> = new Set();
const listeners = new Set<() => void>();

/** 大图在外面的是哪几张 */
export function setPhotosAway(ids: readonly number[]) {
  if (ids.length === away.size && ids.every((id) => away.has(id))) return;
  away = new Set(ids);
  for (const listener of listeners) listener();
}

const subscribe = (listener: () => void) => {
  listeners.add(listener);
  return () => void listeners.delete(listener);
};

/** 墙上的一格登记自己在哪；回它的图是不是正在外面 */
export function usePhotoFrame(id: number, frame: RefObject<HTMLElement | null>): boolean {
  useLayoutEffect(() => {
    const el = frame.current;
    if (!el) return;
    frames.set(id, el);
    return () => {
      if (frames.get(id) === el) frames.delete(id);
    };
  }, [id, frame]);
  return useSyncExternalStore(subscribe, () => away.has(id));
}
