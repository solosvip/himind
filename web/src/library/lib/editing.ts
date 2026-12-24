// 条目页正在改哪一栏：工具栏「更多」里点「改标题」，页面上那一栏换成输入框；draft 是上次没存成时打的字。
import { useSyncExternalStore } from 'react';

export type Editing = { id: string; field: 'title' | 'summary'; draft?: string } | null;

let held: Editing = null;
const listeners = new Set<() => void>();
const subscribe = (listener: () => void) => {
  listeners.add(listener);
  return () => void listeners.delete(listener);
};

export function setEditing(next: Editing): void {
  held = next;
  for (const listener of listeners) listener();
}

export const useEditing = (): Editing => useSyncExternalStore(subscribe, () => held);
