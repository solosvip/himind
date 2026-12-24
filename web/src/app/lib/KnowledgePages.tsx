// 知识库那几页（藏着：Shell.later）：照现在在哪一页画哪一页，数据没到、没要到、还没有内容时各写一句。
import { useMemo } from 'react';
import type { WindowShell } from '../../bridge';
import { useBranch, useTree } from '../../knowledge';
import { focusAsk, KnowledgeTreeView, LimbView, type Target } from '../../knowledge-tree';
import { kbPage, navGo } from '../../nav';
import { Button, CapButton, Capsule, EmptyState } from '../../parts';

/** 树上、名单里点一下：走进那一处 */
const open = (target: Target) => navGo(kbPage([target.kind, target.id]));

function Failed({ offline, message, again }: { offline: boolean; message: string; again(): void }) {
  return (
    <EmptyState icon="alert" title={offline ? '后台没有开' : '知识库没有读出来'} note={message}>
      <Button size="sm" onClick={again}>
        重试
      </Button>
    </EmptyState>
  );
}

function TreePage({ shell }: { shell: WindowShell }) {
  const { tree, again } = useTree(shell);
  // 「现在」跟着数据走：数据没变就不重排
  const now = useMemo(() => new Date().toISOString(), [tree]);
  if (tree.phase === 'loading') return null;
  if (tree.phase === 'failed') return <Failed offline={tree.offline} message={tree.message} again={again} />;
  if (!tree.value.totals.topics) {
    return <EmptyState icon="book" title="知识库暂无内容" note="在任意一条收藏下方点「知识库」，拆解出的内容会按主题排列在这里。" />;
  }
  return <KnowledgeTreeView tree={tree.value} now={now} onOpen={open} />;
}

/** 一个主干、分支、下级分支 */
function LevelPage({ shell, id }: { shell: WindowShell; id: string }) {
  const { branch, again } = useBranch(shell, id);
  const now = useMemo(() => new Date().toISOString(), [branch]);
  if (branch.phase === 'loading') return null;
  if (branch.phase === 'failed') return <Failed offline={branch.offline} message={branch.message} again={again} />;
  if (!branch.value.groups.some((group) => group.topics)) {
    return <EmptyState icon="book" title={`「${branch.value.node.name}」下还没有主题`} />;
  }
  return <LimbView key={id} page={branch.value} now={now} onOpen={open} />;
}

export function KnowledgePages({ shell, path }: { shell: WindowShell; path: readonly string[] }) {
  const [kind, id] = path;
  return kind === 'node' && id ? <LevelPage shell={shell} id={id} /> : <TreePage shell={shell} />;
}

/** 工具栏右边那颗：放大镜，把光标放进底下的提问框 */
export function KbTools() {
  return (
    <Capsule>
      <CapButton icon="search" label="向知识库提问" onClick={focusAsk} />
    </Capsule>
  );
}
