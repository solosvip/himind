// 列表上头挑着看什么、找什么字：工具栏里挑，列表里照着摆。一个方向一份，这扇窗口开着就记得。
import { useSyncExternalStore } from 'react';

export interface Filter {
  /** 知识点：全部、做法、数据、事实、观点；选题：全部、已标星 */
  only: string;
  q: string;
}

export const ALL = '全部';
export const STARRED = '已标星';
const NONE: Filter = { only: ALL, q: '' };
const held = new Map<string, Filter>();
const listeners = new Set<() => void>();
const subscribe = (listener: () => void) => {
  listeners.add(listener);
  return () => void listeners.delete(listener);
};

export function setFilter(direction: string, next: Partial<Filter>): void {
  held.set(direction, { ...(held.get(direction) ?? NONE), ...next });
  for (const listener of listeners) listener();
}

export const useFilter = (direction: string): Filter => useSyncExternalStore(subscribe, () => held.get(direction) ?? NONE);
