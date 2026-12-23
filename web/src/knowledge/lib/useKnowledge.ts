// 页面用的那一层：一扇窗口里同一份数据只要一回。
import { useSyncExternalStore } from 'react';
import type { KnowledgeTree, WindowShell } from '../../bridge';
import { createAsk, type Ask, type Asked } from './asked';

const trees = new WeakMap<WindowShell, Ask<KnowledgeTree>>();

function treeOf(shell: WindowShell): Ask<KnowledgeTree> {
  const found = trees.get(shell);
  if (found) return found;
  const made = createAsk(shell, () => shell.knowledge.tree());
  trees.set(shell, made);
  return made;
}

/** 整棵树 */
export function useTree(shell: WindowShell): { tree: Asked<KnowledgeTree>; again(): void } {
  const ask = treeOf(shell);
  return { tree: useSyncExternalStore(ask.subscribe, ask.get), again: ask.again };
}
