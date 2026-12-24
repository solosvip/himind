// 「移动到…」列哪些地方、「合并到…」「移到别的主题」列哪些主题。
import type { KnowledgeBranch, Ref, TreeNode } from '../../bridge';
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
