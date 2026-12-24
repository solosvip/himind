// 左栏的主干树里，一层上面的那几层（要展开它们，这一层才看得见）。
import type { TreeNode } from '../../bridge';

export function aboveOf(trunks: readonly TreeNode[], id: string, above: readonly string[] = []): string[] {
  for (const node of trunks) {
    if (node.id === id) return [...above];
    const found = aboveOf(node.children, id, [...above, node.id]);
    if (found.length) return found;
  }
  return [];
}
