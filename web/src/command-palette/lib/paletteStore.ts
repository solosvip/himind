// ⌘K 开着没有（第 1 段第 19 张工单）：⌘K、菜单栏「查找或执行操作」都只是叫 openCommandPalette，面板（CommandPalette）照它画。
// 每打开一回 turn 加一，面板从头来（框里空着）；开着时再叫一次不动（和新原型一样）。
import { useSyncExternalStore } from 'react';

interface PaletteState {
  open: boolean;
  turn: number;
}

let state: PaletteState = { open: false, turn: 0 };
const listeners = new Set<() => void>();

function set(next: PaletteState) {
  state = next;
  for (const listener of listeners) listener();
}

export function openCommandPalette() {
  if (!state.open) set({ open: true, turn: state.turn + 1 });
}

export function closeCommandPalette() {
  if (state.open) set({ ...state, open: false });
}

const subscribe = (listener: () => void) => {
  listeners.add(listener);
  return () => {
    listeners.delete(listener);
  };
};

export const useCommandPalette = () => useSyncExternalStore(subscribe, () => state);
