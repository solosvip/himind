// 页面用的那一层：一扇窗口里同一份数据只要一回。
import { useSyncExternalStore } from 'react';
import type { Changed, Directions, KnowledgeBranch, KnowledgeChange, KnowledgeTree, Ref, Result, Topic, TreeNode, WindowShell } from '../../bridge';
import { createAsk, type Ask, type Asked } from './asked';
import { wholeBranch } from './wholeBranch';

interface Held {
  tree?: Ask<KnowledgeTree>;
  branches: Map<string, Ask<KnowledgeBranch>>;
  topics: Map<string, Ask<Topic>>;
  directions?: Ask<Directions>;
}

const windows = new WeakMap<WindowShell, Held>();

function heldOf(shell: WindowShell): Held {
  const found = windows.get(shell);
  if (found) return found;
  const made: Held = { branches: new Map(), topics: new Map() };
  windows.set(shell, made);
  return made;
}

const treeOf = (shell: WindowShell): Ask<KnowledgeTree> => (heldOf(shell).tree ??= createAsk(shell, () => shell.knowledge.tree()));

function branchOf(shell: WindowShell, id: string): Ask<KnowledgeBranch> {
  const { branches } = heldOf(shell);
  const found = branches.get(id);
  if (found) return found;
  const made = createAsk(shell, () => wholeBranch(shell.knowledge, id));
  branches.set(id, made);
  return made;
}

function topicOf(shell: WindowShell, id: string): Ask<Topic> {
  const { topics } = heldOf(shell);
  const found = topics.get(id);
  if (found) return found;
  const made = createAsk(shell, () => shell.knowledge.topic(id));
  topics.set(id, made);
  return made;
}

const directionsOf = (shell: WindowShell): Ask<Directions> => (heldOf(shell).directions ??= createAsk(shell, () => shell.knowledge.directions()));

/** 拆解方向（左栏一个方向一行、列表照它排）；active 是假的时候不去要 */
export function useDirections(shell: WindowShell, active = true): { directions: Asked<Directions> | undefined; again(): void } {
  const ask = active ? directionsOf(shell) : null;
  return { directions: useSyncExternalStore(ask ? ask.subscribe : nothing, () => ask?.get()), again: () => ask?.again() };
}

/** 整棵树 */
export function useTree(shell: WindowShell): { tree: Asked<KnowledgeTree>; again(): void } {
  const ask = treeOf(shell);
  return { tree: useSyncExternalStore(ask.subscribe, ask.get), again: ask.again };
}

const nothing = () => () => {};

/** 一共几个主题（工具栏标题后面那个数）；active 是假的时候不去要 */
export function useTopicTotal(shell: WindowShell, active: boolean): number | undefined {
  const ask = active ? treeOf(shell) : null;
  return useSyncExternalStore(ask ? ask.subscribe : nothing, () => {
    const tree = ask?.get();
    return tree?.phase === 'ready' ? tree.value.totals.topics : undefined;
  });
}

/** 一个主题挂在哪几层下面（左栏跟着走用）；不在主题页时不去要 */
export function useTopicPath(shell: WindowShell, id: string | undefined): readonly Ref[] | undefined {
  const ask = id ? topicOf(shell, id) : null;
  const held = useSyncExternalStore(ask ? ask.subscribe : nothing, () => ask?.get());
  return held?.phase === 'ready' ? held.value.path : undefined;
}

/** 一个主干、分支、下级分支的页 */
export function useBranch(shell: WindowShell, id: string): { branch: Asked<KnowledgeBranch>; again(): void } {
  const ask = branchOf(shell, id);
  return { branch: useSyncExternalStore(ask.subscribe, ask.get), again: ask.again };
}

/** 一个主题的页 */
export function useTopic(shell: WindowShell, id: string): { topic: Asked<Topic>; again(): void } {
  const ask = topicOf(shell, id);
  return { topic: useSyncExternalStore(ask.subscribe, ask.get), again: ask.again };
}

/** 改一样东西。改成了把动到的主题重新要一次（后台随后也会说知识库变了）；没改成原样交回原因 */
export async function changeKnowledge(shell: WindowShell, change: KnowledgeChange): Promise<Result<Changed>> {
  const done = await shell.knowledge.change(change);
  if (done.ok) for (const id of done.value.topics) heldOf(shell).topics.get(id)?.again();
  return done;
}

function inTree(nodes: readonly TreeNode[], id: string): string | undefined {
  for (const node of nodes) {
    if (node.id === id) return node.name;
    const below = node.topicList?.find((topic) => topic.id === id)?.name ?? inTree(node.children, id);
    if (below !== undefined) return below;
  }
  return undefined;
}

/** 已经要来的数据里，这个号叫什么（工具栏的标题、「返回 …」用）；还没见过的回 undefined */
export function knownName(shell: WindowShell, id: string): string | undefined {
  const { tree, branches, topics } = heldOf(shell);
  const open = topics.get(id)?.get();
  if (open?.phase === 'ready') return open.value.name;
  const whole = tree?.get();
  const found = whole?.phase === 'ready' ? inTree(whole.value.trunks, id) : undefined;
  if (found !== undefined) return found;
  const page = branches.get(id)?.get();
  return page?.phase === 'ready' ? page.value.node.name : undefined;
}
