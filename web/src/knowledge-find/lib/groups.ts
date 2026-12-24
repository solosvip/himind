// 找到的主题、说法排成右边那一栏的一组一组。只有计算。
import type { FoundClaim, KnowledgeFound, Ref, TreeNode } from '../../bridge';

/** 右边最多几个主题、一个主题最多几句、最多几个条目 */
export const MOST = { groups: 6, says: 3, entries: 8 };

export interface Group {
  id: string;
  name: string;
  /** 挂在哪几层下面，从主干往下；不知道是空的 */
  path: readonly Ref[];
  /** 一句话：没有对上的说法时写它 */
  line: string | null;
  says: readonly FoundClaim[];
}

/** 一个主题挂在哪几层下面。主题多到树上只给数、不列名字时找不到，回空的 */
function placeIn(nodes: readonly TreeNode[], id: string): readonly Ref[] {
  for (const node of nodes) {
    const here = { id: node.id, name: node.name };
    if (node.topicList?.some((topic) => topic.id === id)) return [here];
    const below = placeIn(node.children, id);
    if (below.length) return [here, ...below];
  }
  return [];
}

/** 先照找到的主题，再接只有说法对上的那些主题（它们在哪，从树上看） */
export function groupsOf({ topics, claims }: Pick<KnowledgeFound, 'topics' | 'claims'>, trunks: readonly TreeNode[]): Group[] {
  const known = new Set(topics.map((topic) => topic.id));
  const others = new Map(claims.filter((one) => !known.has(one.topic.id)).map((one) => [one.topic.id, one.topic]));
  const all = [...topics, ...[...others.values()].map((topic) => ({ ...topic, line: null, path: placeIn(trunks, topic.id) }))];
  return all.slice(0, MOST.groups).map(({ id, name, path, line }) => ({
    id, name, path, line,
    says: claims.filter((one) => one.topic.id === id).slice(0, MOST.says),
  }));
}

/** 它在树上是哪一处：主题自己，再往上一层一层到主干（树上没单独画出来的，亮它上面那一层） */
export const chainOf = ({ id, path }: Pick<Group, 'id' | 'path'>): string[] => [id, ...path.map((one) => one.id).reverse()];
