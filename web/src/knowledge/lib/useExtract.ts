// 拆解的进度、一条收藏拆出了什么：和别的知识库数据一样，一扇窗口里只要一回，变了再要。
import { useSyncExternalStore } from 'react';
import type { ExtractJob, Grown, WindowShell } from '../../bridge';
import { createAsk, type Ask, type Asked } from './asked';

/** 进度反过来：只有进度号（j 开头）动了、或者没带号时才重取——内容的改动和进度无关 */
export const progressChanged = (ids?: string[]) => !ids?.length || ids.some((id) => id.startsWith('j'));

interface Held {
  jobs?: Ask<readonly ExtractJob[]>;
  grown: Map<string, Ask<Grown>>;
}

const windows = new WeakMap<WindowShell, Held>();

function heldOf(shell: WindowShell): Held {
  const found = windows.get(shell);
  if (found) return found;
  const made: Held = { grown: new Map() };
  windows.set(shell, made);
  return made;
}

export const jobsOf = (shell: WindowShell): Ask<readonly ExtractJob[]> =>
  (heldOf(shell).jobs ??= createAsk(shell, () => shell.extract.jobs(), progressChanged));

function grownOf(shell: WindowShell, key: string): Ask<Grown> {
  const { grown } = heldOf(shell);
  const found = grown.get(key);
  if (found) return found;
  const made = createAsk(shell, () => shell.extract.grown(key));
  grown.set(key, made);
  return made;
}

const nothing = () => () => {};

/** 拆解的进度；active 是假的时候不去要 */
export function useJobs(shell: WindowShell, active = true): Asked<readonly ExtractJob[]> | undefined {
  const ask = active ? jobsOf(shell) : null;
  return useSyncExternalStore(ask ? ask.subscribe : nothing, () => ask?.get());
}

/** 这一条收藏拆出了什么；key 没有（旧后台没给编号）时不去要 */
export function useGrown(shell: WindowShell, key: string | null): Grown | undefined {
  const ask = key ? grownOf(shell, key) : null;
  const asked = useSyncExternalStore(ask ? ask.subscribe : nothing, () => ask?.get());
  return asked?.phase === 'ready' ? asked.value : undefined;
}
