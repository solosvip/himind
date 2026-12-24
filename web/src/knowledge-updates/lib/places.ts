// 「放到哪」的候选：能放新主题的主干、分支、下级分支；全部主题（树上主题太多时树里没有名单，按主干另要）。
import type { Nearby, TopicRow, TreeNode, WindowShell } from '../../bridge';

export interface Choice {
  readonly id: string;
  readonly name: string;
  /** 在哪几层下面，写在名字后面，打字也找得到 */
  readonly note: string;
}

const under = (path: readonly string[]) => path.join(' › ');

/** 待归类的一项像树上哪一处：有像的主题认头一个；没有的认头一处主干、分支，只说明大概在哪一带 */
export const nearest = (near: readonly Nearby[]) => near.find((one) => one.kind === 'topic') ?? near[0];
/** 新主题先放在哪几层下面：像的是主题就和它同一支，是主干、分支就是它自己那一支 */
export const branchNear = (near: Nearby | undefined) => (!near ? [] : near.kind === 'topic' ? near.path : [...near.path, near.name]);
/** 页上怎么写：主题只写名字，主干、分支连上面几层一起写 */
export const nearName = (near: Nearby) => (near.kind === 'topic' ? near.name : under(branchNear(near)));

/**
 * 能放新主题的几层。near 是相近主题所在的几层名字：就是它的那一层排最前，它上面几层接着，别的照树上的顺序。
 */
export function branchChoices(trunks: readonly TreeNode[], near: readonly string[]): Choice[] {
  const out: (Choice & { close: number })[] = [];
  const walk = (node: TreeNode, above: readonly string[]) => {
    const path = [...above, node.name];
    const close = path.every((name, i) => near[i] === name) ? path.length : 0;
    out.push({ id: node.id, name: node.name, note: under(above), close });
    for (const child of node.children) walk(child, path);
  };
  for (const trunk of trunks) walk(trunk, []);
  return out.sort((a, b) => b.close - a.close).map(({ close: _, ...choice }) => choice);
}

/** 树里带着名单的主题；没带的主干另要（见 loadTopics） */
export function topicChoices(trunks: readonly TreeNode[]): { choices: Choice[]; missing: TreeNode[] } {
  const choices: Choice[] = [];
  const missing: TreeNode[] = [];
  for (const trunk of trunks) {
    const found: Choice[] = [];
    let whole = true;
    const walk = (node: TreeNode, above: readonly string[]) => {
      const path = [...above, node.name];
      if (node.topicList === null && node.topics > 0) whole = false;
      for (const topic of node.topicList ?? []) found.push({ id: topic.id, name: topic.name, note: under(path) });
      for (const child of node.children) walk(child, path);
    };
    walk(trunk, []);
    if (whole) choices.push(...found);
    else missing.push(trunk);
  }
  return { choices, missing };
}

/** 一根主干下面的全部主题，一截一截要完；要不到的回空 */
export async function loadTopics(shell: WindowShell, trunk: TreeNode): Promise<Choice[]> {
  const rows: TopicRow[] = [];
  for (;;) {
    const page = await shell.knowledge.topics(trunk.id, rows.length);
    if (!page.ok || !page.value.rows.length) break;
    rows.push(...page.value.rows);
    if (rows.length >= page.value.total) break;
  }
  return rows.map((row) => ({ id: row.id, name: row.name, note: trunk.name }));
}
