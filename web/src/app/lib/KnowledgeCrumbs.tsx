// 知识库往下走了几层时，工具栏的标题写成一条路：知识树 › 主干 › 分支，前面几段点一下回到那一层。
import { Fragment } from 'react';
import type { Ref, WindowShell } from '../../bridge';
import { Icon } from '../../icons';
import { useBranch, useEntry, useTopicIf } from '../../knowledge';
import { kbPage, navGo, ORIGINAL, topicAt } from '../../nav';
import './knowledgeCrumbs.css';

/** 上面几层点得回去：above 是主干、分支，pages 是它归在下面的那几页；here 是现在这一页的名字，数据没到时不写 */
function Trail({ above, pages = [], here }: { above: readonly Ref[]; pages?: readonly Ref[]; here: string | undefined }) {
  const steps = [...above.map((one) => ({ ...one, kind: 'node' })), ...pages.map((one) => ({ ...one, kind: 'topic' }))];
  return (
    <span className="tb-crumb">
      <button type="button" className="part-focus" onClick={() => navGo(kbPage(), { root: true })}>
        知识树
      </button>
      {steps.map((step) => (
        <Fragment key={step.id}>
          <Icon name="chevronR" size="sm" />
          <button type="button" className="part-focus" onClick={() => navGo(kbPage([step.kind, step.id]))}>
            {step.name}
          </button>
        </Fragment>
      ))}
      {here !== undefined && (
        <>
          <Icon name="chevronR" size="sm" />
          <span aria-current="page">{here}</span>
        </>
      )}
    </span>
  );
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
  return (
    <span className="tb-crumb">
      {page && (
        <>
          <button type="button" className="part-focus" onClick={() => navGo(kbPage(['list', page.direction.id]), { root: true })}>
            {page.direction.name}
          </button>
          <Icon name="chevronR" size="sm" />
          <span aria-current="page">{page.title}</span>
        </>
      )}
    </span>
  );
}

/** 走进去的那几页才写成一条路：主干、分支、主题、一条收藏的原文、条目 */
export const crumbed = ([kind, id]: readonly string[]) => id !== undefined && kind !== 'list' && kind !== 'find';

export function KnowledgeCrumbs({ shell, path }: { shell: WindowShell; path: readonly string[] }) {
  const [kind, id] = path;
  if (kind === 'entry') return <EntryCrumbs shell={shell} id={id!} />;
  return kind === 'topic' || kind === ORIGINAL ? <TopicCrumbs shell={shell} path={path} /> : <BranchCrumbs shell={shell} id={id!} />;
}
