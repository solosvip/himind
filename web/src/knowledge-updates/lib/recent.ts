// 最近更新里的一回：动了哪几个主题、各做了什么，树上点亮哪几处、这一条拿什么当题目、哪一根是新建出来能挪地方的。
import type { TreeNode, Update } from '../../bridge';

/** 几层名字连起来认一处：同名的分支可以在不同的主干下 */
const key = (names: readonly string[]) => names.join('\n');

function byPath(trunks: readonly TreeNode[]): Map<string, string> {
  const found = new Map<string, string>();
  const walk = (node: TreeNode, above: readonly string[]) => {
    const path = [...above, node.name];
    found.set(key(path), node.id);
    for (const child of node.children) walk(child, path);
  };
  for (const trunk of trunks) walk(trunk, []);
  return found;
}

type Step = Update['did'][number];

/** 这一回动了哪几个主题，各做了几件：一条收藏常给同一个主题补好几处，收到一起，名字只写一回 */
export function byTopic(did: readonly Step[]): { topic: Step['topic']; lines: string[] }[] {
  const found = new Map<string, { topic: Step['topic']; lines: string[] }>();
  for (const { topic, text } of did) {
    const known = found.get(topic.id);
    if (known) known.lines.push(text);
    else found.set(topic.id, { topic, lines: [text] });
  }
  return [...found.values()];
}

/** 这一回动到的几处，每处一串号：主题自己，再往上一层一层到主干（树上没单独画出来的，亮它上面那一层） */
export function chains(trunks: readonly TreeNode[], update: Pick<Update, 'did'>): string[][] {
  const known = byPath(trunks);
  return byTopic(update.did).map(({ topic }) => [
    topic.id,
    ...topic.path.map((_, i) => known.get(key(topic.path.slice(0, topic.path.length - i)))).filter((id): id is string => id !== undefined),
  ]);
}

/** 这条收藏是哪天收进来的，照这台电脑的日子（2026-12-07），和土里那几组对得上 */
export function dayOf(time: string): string {
  const at = new Date(time);
  return `${at.getFullYear()}-${String(at.getMonth() + 1).padStart(2, '0')}-${String(at.getDate()).padStart(2, '0')}`;
}

/** 这一条的题目：拆出它的那个条目、那条收藏；都没有的（用户自己改的、重新核对标记的）写头一步做了什么，做了几处带上数 */
export function titleOf({ entry, item, did }: Pick<Update, 'entry' | 'item' | 'did'>): string {
  const first = did[0]?.text ?? '';
  return entry?.title || item?.title || (did.length > 1 ? `${first} 等 ${did.length} 处` : first);
}

/** 这一回是谁带来的：我改的、哪位作者的收藏；不是哪条收藏带来的，是 AI 重新核对了标记 */
export function broughtBy(update: Pick<Update, 'by' | 'entry' | 'item'>, source: string | undefined): string {
  if (update.by === 'user') return '我改的';
  return update.item?.author || source || (update.entry ? 'AI 归入' : 'AI 查证');
}

/** 这一回新建出来的主题：放错了能挪到别的分支。往已有主题里补的，进主题页挪那几句 */
export const movable = (update: Pick<Update, 'did' | 'undoneAt'>) =>
  update.undoneAt ? undefined : update.did.find((step) => step.what === 'new_topic')?.topic;
