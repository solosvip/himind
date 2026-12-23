// 进知识库要处理哪几条（第 34 张工单）：哪里都能叫 startIntake（行上的按钮、详情工具栏、菜单、L、⌘K、拖到侧栏的知识库上），
// 窗口里只有一个进知识库的弹出窗口（IntakeSheet）照这里画。几条一起进是逐条处理：一条入完库换下一条，取消就都不进了。
import { useSyncExternalStore } from 'react';
import type { Item } from '../../bridge';

export interface IntakeRun {
  /** 这一批的编号：换了一批，窗口从头来 */
  turn: number;
  items: readonly Item[];
  /** 正在处理第几条（从 0 数） */
  at: number;
}

let run: IntakeRun | null = null;
let turns = 0;
const listeners = new Set<() => void>();
const set = (next: IntakeRun | null) => {
  run = next;
  for (const listener of listeners) listener();
};

/** 开始进知识库（已经开着一批时不打断它） */
export function startIntake(items: readonly Item[]) {
  if (run || !items.length) return;
  set({ turn: ++turns, items, at: 0 });
}

/** 这一条入完库：换下一条；没有了就关上 */
export function nextIntake() {
  if (!run) return;
  set(run.at + 1 < run.items.length ? { ...run, at: run.at + 1 } : null);
}

export function closeIntake() {
  set(null);
}

export function useIntakeRun(): IntakeRun | null {
  return useSyncExternalStore(
    (listener) => {
      listeners.add(listener);
      return () => listeners.delete(listener);
    },
    () => run,
  );
}
