// 待归类和最近更新：一扇窗口里各要一份，左栏的数、两页都照它。
import { useSyncExternalStore } from 'react';
import type { Recent, Waiting, WindowShell } from '../../bridge';
import type { Asked } from './asked';
import { createFeed, type Feed } from './feed';

interface Held {
  waiting?: Feed<Waiting>;
  recent?: Feed<Recent>;
}

const windows = new WeakMap<WindowShell, Held>();

function heldOf(shell: WindowShell): Held {
  const found = windows.get(shell);
  if (found) return found;
  const made: Held = {};
  windows.set(shell, made);
  return made;
}

const waitingOf = (shell: WindowShell): Feed<Waiting> => (heldOf(shell).waiting ??= createFeed(shell, (offset) => shell.knowledge.waiting(offset)));
const recentOf = (shell: WindowShell): Feed<Recent> => (heldOf(shell).recent ??= createFeed(shell, (offset) => shell.knowledge.recent(offset)));

const nothing = () => () => {};

/** 哪一页没开着就不去要 */
function useFeed<T extends Waiting | Recent>(feed: Feed<T> | null): { held: Asked<T> | undefined; again(): void; more(): void } {
  const held = useSyncExternalStore(feed ? feed.subscribe : nothing, () => feed?.get());
  return { held, again: () => feed?.again(), more: () => feed?.more() };
}

export const useWaiting = (shell: WindowShell, active = true) => useFeed(active ? waitingOf(shell) : null);
export const useRecent = (shell: WindowShell, active = true) => useFeed(active ? recentOf(shell) : null);

/** 待归类一共几样：几项、几摞、几对（左栏那个数也这么数） */
export const waitingCount = ({ total, stacks, twins }: Waiting) => total + stacks.length + twins.length;

/** 改过知识库：要过的这两份重要一遍（后台随后也会说知识库变了） */
export function refreshRecords(shell: WindowShell): void {
  const held = windows.get(shell);
  held?.waiting?.again();
  held?.recent?.again();
}
