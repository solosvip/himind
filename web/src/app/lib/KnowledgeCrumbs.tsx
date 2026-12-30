// 知识库往下走了几层时，工具栏的标题写成一条路：知识树 › 主干 › 分支，前面几段点一下回到那一层（样子和放不下怎么收在 CrumbPath.tsx）。
import type { Ref, WindowShell } from '../../bridge';
import { useBranch, useEntry, useTopicIf } from '../../knowledge';
import { kbPage, navGo, ORIGINAL, topicAt } from '../../nav';
import { CrumbPath } from './CrumbPath';

/** 上面几层点得回去：above 是主干、分支，pages 是它归在下面的那几页；here 是现在这一页的名字，数据没到时不写 */
function Trail({ above, pages = [], here }: { above: readonly Ref[]; pages?: readonly Ref[]; here: string | undefined }) {
  const go = (kind: string) => ({ id, name }: Ref) => ({ id, name, onGo: () => navGo(kbPage([kind, id])) });
  const tree = { id: 'tree', name: '知识树', onGo: () => navGo(kbPage(), { root: true }) };
  return <CrumbPath steps={[tree, ...above.map(go('node')), ...pages.map(go('topic')), ...(here === undefined ? [] : [{ id: 'here', name: here }])]} />;
}

function BranchCrumbs({ shell, id }: { shell: WindowShell; id: string }) {
  const { branch } = useBranch(shell, id);
  const page = branch.phase === 'ready' ? branch.value : null;
  return <Trail above={page?.path ?? []} here={page?.node.name} />;
}

/** 主题页：路上只写到它挂着的那一层、归在下面的那一页，题目在页面里写着。看一条收藏的原文也一样，那个主题的名字在题目上面；没有主题的写「原文」 */
function TopicCrumbs({ shell, path }: { shell: WindowShell; path: readonly string[] }) {
  const topic = useTopicIf(shell, topicAt(path)), alone = path[0] === ORIGINAL && (!topic || topic.phase === 'failed');
  const { path: above, above: pages } = topic?.phase === 'ready' ? topic.value : { path: [], above: [] };
  return <Trail above={above} pages={pages} here={alone ? '原文' : undefined} />;
}

/** 条目页：它是哪个拆解方向的（点一下看那个方向的列表） › 题目。没有自己列表的那一样写「知识树」 */
function EntryCrumbs({ shell, id }: { shell: WindowShell; id: string }) {
  const { entry } = useEntry(shell, id);
  const page = entry?.phase === 'ready' ? entry.value : null;
  if (page?.direction.onTree) return <Trail above={[]} here={page.title} />;
  if (!page) return null;
  const { id: list, name } = page.direction;
  return <CrumbPath steps={[{ id: list, name, onGo: () => navGo(kbPage(['list', list]), { root: true }) }, { id: 'here', name: page.title }]} />;
}

/** 走进去的那几页才写成一条路：主干、分支、主题、一条收藏的原文、条目 */
export const crumbed = ([kind, id]: readonly string[]) => id !== undefined && kind !== 'list' && kind !== 'find';

export function KnowledgeCrumbs({ shell, path }: { shell: WindowShell; path: readonly string[] }) {
  const [kind, id] = path;
  if (kind === 'entry') return <EntryCrumbs shell={shell} id={id!} />;
  return kind === 'topic' || kind === ORIGINAL ? <TopicCrumbs shell={shell} path={path} /> : <BranchCrumbs shell={shell} id={id!} />;
}
