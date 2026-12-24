// 图片墙调到多大（图片页第 01 张）：工具栏那颗滑块、⌘+ ⌘− ⌘0、触控板捏合都改这一份，墙照它摆。
// 记的是比自动挑的那一档大几档（负的是小几档）：窗口宽窄、图多图少时一共几档不一样，记第几档会对不上。
// 存在本机网页里，关掉再开还在。墙摆好了报一共几档、现在第几档（steps），滑块照它画；墙不在页面上时是 null，滑块不出现。
// 指着哪张（hover）时，换档那张停在原来的高度。
import { useSyncExternalStore } from 'react';

const KEY = 'himind.photoZoom';

export interface PhotoZoom {
  zoom: number;
  steps: { count: number; at: number; start: number } | null;
}

const listeners = new Set<() => void>();
let state: PhotoZoom = { zoom: read(), steps: null };
let hover: number | null = null;

function read(): number {
  try {
    const saved = Number(localStorage.getItem(KEY));
    return Number.isInteger(saved) ? saved : 0;
  } catch {
    return 0;
  }
}

function set(next: PhotoZoom) {
  state = next;
  for (const listener of listeners) listener();
}

export function reportSteps(steps: PhotoZoom['steps']) {
  const was = state.steps;
  if (was?.count === steps?.count && was?.at === steps?.at && was?.start === steps?.start) return;
  set({ ...state, steps });
}

/** 换到第几档（从 0 起，小的在前）；'start' 是回到自动挑的那一档 */
export function zoomTo(to: number | 'start') {
  const { steps } = state;
  if (!steps) return;
  const at = to === 'start' ? steps.start : Math.min(steps.count - 1, Math.max(0, to));
  const zoom = at - steps.start;
  if (at === steps.at && zoom === state.zoom) return;
  try {
    localStorage.setItem(KEY, String(zoom));
  } catch {
    // 存不下（存储被关）：这一回照样换，下回打开还是自动挑的那一档
  }
  set({ zoom, steps: { ...steps, at } });
}

/** 大一档、小一档 */
export const zoomBy = (dir: 1 | -1) => state.steps && zoomTo(state.steps.at + dir);

export const hoverPhoto = (id: number | null) => void (hover = id);
export const hoveredPhoto = () => hover;

const subscribe = (listener: () => void) => {
  listeners.add(listener);
  return () => void listeners.delete(listener);
};
export const usePhotoZoom = (): PhotoZoom => useSyncExternalStore(subscribe, () => state);
