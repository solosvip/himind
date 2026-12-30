// 停在树上看一眼：指针指着哪片叶子、那张小卡放哪、一处底下最近更新的是哪几个主题。只有计算。
import type { TreeNode, TreeTopic } from '../../bridge';
import { clamp } from '../../strands';
import type { Stem, StemLeaf } from './arrange';

/** 指针指着茎上的哪片叶子（坐标在树那一张纸上）；停在叶子上头的名字上是 null */
export function leafAt(stem: Pick<Stem, 'x' | 'y' | 'tall' | 'leaves'>, x: number, y: number): StemLeaf | null {
  if (y < stem.y - stem.tall - 3) return null;
  let best: StemLeaf | null = null;
  let near = Infinity;
  for (const leaf of stem.leaves) {
    // 叶子从叶柄往外长：按它中间那一点算远近
    const angle = (leaf.turn * Math.PI) / 180;
    const off = Math.hypot(stem.x + Math.sin(angle) * leaf.radius * 0.6 - x, stem.y - leaf.up - Math.cos(angle) * leaf.radius * 0.6 - y);
    if (off < near) [best, near] = [leaf, off];
  }
  return best;
}

/** 卡和叶子隔多远、离看得见的左右两边至少多远、离顶至少多远 */
const GAP = 14;
const EDGE = 16;
const TOP = 8;

export interface Field {
  /** 现在看得见的左右两边（树比窗口宽时能左右滚） */
  from: number;
  to: number;
  /** 卡的底边最低到哪（提问的框上头） */
  bottom: number;
}

/** 卡放哪：先放叶子右边，放不下放左边；上下夹在顶和底下的框之间 */
export function cardAt(stem: Pick<Stem, 'x' | 'y' | 'radius' | 'tall'>, card: { width: number; height: number }, field: Field) {
  const right = stem.x + stem.radius + GAP;
  const fits = right + card.width <= field.to - EDGE;
  const left = fits ? right : Math.max(field.from + EDGE, stem.x - stem.radius - GAP - card.width);
  return { left: Math.round(left), top: Math.round(clamp(stem.y - stem.tall - 12, TOP, field.bottom - card.height)) };
}

/** 一处底下的主题，最近更新的在前；主题太多、后台没逐个给的那几处不在里头 */
export function recentTopics(trunks: readonly TreeNode[], id: string): TreeTopic[] {
  const under = (node: TreeNode): TreeTopic[] => [...(node.topicList ?? []), ...node.children.flatMap(under)];
  const find = (nodes: readonly TreeNode[]): TreeNode | undefined => {
    for (const node of nodes) {
      const found = node.id === id ? node : find(node.children);
      if (found) return found;
    }
    return undefined;
  };
  const node = find(trunks);
  return node ? under(node).sort((a, b) => b.updatedAt.localeCompare(a.updatedAt)) : [];
}
