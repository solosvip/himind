// 「移动到…」列哪些地方、能归在哪些主题下面，「合并到…」「移到别的主题」列哪些主题。
import type { KnowledgeBranch, Ref, Topic, TreeNode } from '../../bridge';
import type { MenuEntry } from '../../parts';

/** 主干、分支、下级分支一层层列；有下一层的，点开先是「就放在这一层」。现在挂着的那一层打勾、点不动 */
export function placeEntries(nodes: readonly TreeNode[], at: string | undefined, pick: (node: TreeNode) => void): MenuEntry[] {
  return nodes.map((node) => {
    const here = { label: node.name, checked: node.id === at, disabled: node.id === at, onSelect: () => pick(node) };
    if (!node.children.length) return here;
    return { label: node.name, submenu: [here, { kind: 'separator' }, ...placeEntries(node.children, at, pick)] };
  });
}

/** 同一层的主题排前面，再是相关主题；不含自己，不重复 */
export function nearbyTopics(page: Pick<KnowledgeBranch, 'groups'> | null, related: readonly Ref[], self: string): Ref[] {
  const beside = page?.groups.flatMap((group) => group.rows.map(({ id, name }) => ({ id, name }))) ?? [];
  const all = [...beside, ...related].filter((one) => one.id !== self);
  return [...new Map(all.map((one) => [one.id, one])).values()];
}

/** 能归在哪几页下面：不列它自己、它下面的几页、它现在的上一页。再往下几层的列着，后台说绕成圈了就不动 */
export function parentsFor<T extends { id: string }>(all: readonly T[], { id, above, below }: Pick<Topic, 'id' | 'above' | 'below'>): T[] {
  const not = new Set([id, ...below.map((one) => one.id), above.at(-1)?.id]);
  return all.filter((one) => !not.has(one.id));
}
