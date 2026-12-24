// 在知识库里找：一扇窗口里找过的每一句留一份，退回来马上是原来那些。
import { useSyncExternalStore } from 'react';
import type { KnowledgeFound, WindowShell } from '../../bridge';
import type { Asked } from './asked';
import { createFind, type Find } from './finds';

/** 留着最近几句 */
const KEPT = 20;

const windows = new WeakMap<WindowShell, Map<string, Find>>();

function findOf(shell: WindowShell, q: string): Find {
  const held = windows.get(shell) ?? new Map<string, Find>();
  windows.set(shell, held);
  const find = held.get(q) ?? createFind(shell, (wait) => shell.knowledge.find(q, { wait }));
  // 刚看的排最后，多出来的从最早的丢起
  held.delete(q);
  held.set(q, find);
  for (const [old, one] of held) {
    if (held.size <= KEPT) break;
    one.close();
    held.delete(old);
  }
  return find;
}

/** 找一句话 */
export function useFind(shell: WindowShell, q: string): { found: Asked<KnowledgeFound>; again(): void } {
  const find = findOf(shell, q);
  return { found: useSyncExternalStore(find.subscribe, find.get), again: find.again };
}
