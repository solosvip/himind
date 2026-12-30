// 列表上头挑着看什么、找什么字：工具栏里挑，列表里照着摆。一个方向一份，这扇窗口开着就记得。
import { useSyncExternalStore } from 'react';
import type { IdeaState } from '../../bridge';

export interface Filter {
  /** 知识点：全部、做法、数据、事实、观点 */
  only: string;
  q: string;
  /** 选题：看未写、已写、已过时里的哪一种；再只看标星的 */
  state: IdeaState;
  starred: boolean;
}

export const ALL = '全部';
const NONE: Filter = { only: ALL, q: '', state: 'unwritten', starred: false };
const held = new Map<string, Filter>();
const listeners = new Set<() => void>();
const subscribe = (listener: () => void) => {
  listeners.add(listener);
  return () => void listeners.delete(listener);
};

export function setFilter(direction: string, next: Partial<Filter>): void {
  held.set(direction, { ...filterOf(direction), ...next });
  for (const listener of listeners) listener();
}

export const filterOf = (direction: string): Filter => held.get(direction) ?? NONE;
export const useFilter = (direction: string): Filter => useSyncExternalStore(subscribe, () => filterOf(direction));

/** 这个方向的列表现在看的是哪一种选题（工具栏标题后面那个数照它写） */
export const useIdeaState = (direction: string | undefined): IdeaState => useFilter(direction ?? '').state;
