// 目录的状态（照新原型 目录.js）：左边那一栏开着没有（换一篇也记着）、这一篇放不放得下那一栏、正在看的这一篇怎么滑到一节、亮着哪一节。
// 详情里的那一篇（TocLayout）登记自己；工具栏的目录按钮（TocButton）、正文里「#某一节」的链接都经这里滑过去。
import { useSyncExternalStore } from 'react';

/** 目录里的一项：节的名字、正文里那一节的编号（元素 id 是「sec-」加它）、第几层（1 是节，2 是节里的小标题） */
export interface TocItem {
  t: string;
  id: string;
  lv: 1 | 2;
}

interface TocState {
  /** 左边那一栏开着（工具栏的目录按钮收起、展开它） */
  shown: boolean;
  /** 正在看的这一篇放得下左边那一栏 */
  wide: boolean;
  /** 亮着哪一节 */
  current: string | null;
  /** 正在看的这一篇的目录（工具栏的目录按钮弹出的小目录照它列）；没有在看的是空的 */
  items: readonly TocItem[];
}

let state: TocState = { shown: true, wide: false, current: null, items: [] };
const listeners = new Set<() => void>();
let jumper: ((id: string) => void) | null = null;

function set(patch: Partial<TocState>) {
  const next = { ...state, ...patch };
  if (next.shown === state.shown && next.wide === state.wide && next.current === state.current && next.items === state.items) return;
  state = next;
  listeners.forEach((one) => one());
}

export const tocStore = {
  get: () => state,
  subscribe(listener: () => void) {
    listeners.add(listener);
    return () => listeners.delete(listener);
  },
  setWide: (wide: boolean) => set({ wide }),
  setCurrent: (current: string | null) => set({ current }),
  toggle: () => set({ shown: !state.shown }),
  /** 详情里的那一篇登记怎么滑过去；换掉、关掉时登记 null（目录也清空） */
  register(jump: ((id: string) => void) | null) {
    jumper = jump;
    if (!jump) set({ items: [], current: null });
  },
  /** 这一篇的目录有哪几项 */
  list: (items: readonly TocItem[]) => set({ items }),
};

/** 滑到这一篇里的一节（目录、正文里「#某一节」的链接都用它） */
export function jumpToSection(id: string): void {
  jumper?.(id);
}

export function useToc(): TocState {
  return useSyncExternalStore(tocStore.subscribe, tocStore.get, tocStore.get);
}
