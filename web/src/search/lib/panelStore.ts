// 搜索面板开着没有、打开时先放好哪些条件（第 18 张工单）。⌘F、⇧⌘F、工具栏的放大镜、侧栏的「搜索全部内容」都只是叫 openSearch；
// 面板（SearchPanel）照它画。开着时再叫一次不换条件（和新原型一样）；每打开一回 turn 加一，面板照新条件从头来。
import { useSyncExternalStore } from 'react';
import type { PanelQuery } from './panel';

interface PanelState {
  open: boolean;
  query: PanelQuery | null;
  turn: number;
}

let state: PanelState = { open: false, query: null, turn: 0 };
const listeners = new Set<() => void>();

function set(next: PanelState) {
  state = next;
  for (const listener of listeners) listener();
}

export function openSearch(query: PanelQuery) {
  if (!state.open) set({ open: true, query, turn: state.turn + 1 });
}

export function closeSearch() {
  if (state.open) set({ ...state, open: false });
}

const subscribe = (listener: () => void) => {
  listeners.add(listener);
  return () => {
    listeners.delete(listener);
  };
};

export const useSearchPanel = () => useSyncExternalStore(subscribe, () => state);
