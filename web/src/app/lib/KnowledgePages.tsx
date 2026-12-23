// 知识库那几页（藏着：Shell.later）：照现在在哪一页画哪一页，数据没到、没要到、还没有内容时各写一句。
import { useMemo } from 'react';
import type { WindowShell } from '../../bridge';
import { useTree } from '../../knowledge';
import { focusAsk, KnowledgeTreeView } from '../../knowledge-tree';
import { Button, CapButton, Capsule, EmptyState } from '../../parts';

export function KnowledgePages({ shell }: { shell: WindowShell }) {
  const { tree, again } = useTree(shell);
  // 「现在」跟着数据走：数据没变就不重排
  const now = useMemo(() => new Date().toISOString(), [tree]);
  if (tree.phase === 'loading') return null;
  if (tree.phase === 'failed') {
    return (
      <EmptyState icon="alert" title={tree.offline ? '后台没有开' : '知识库没有读出来'} note={tree.message}>
        <Button size="sm" onClick={again}>
          重试
        </Button>
      </EmptyState>
    );
  }
  if (!tree.value.totals.topics) {
    return <EmptyState icon="book" title="知识库还是空的" note="在任意一条收藏底下点「知识库」，拆出来的内容会按主题排在这里。" />;
  }
  return <KnowledgeTreeView tree={tree.value} now={now} onOpen={() => {}} />;
}

/** 工具栏右边那颗：放大镜，把光标放进底下的提问框 */
export function KbTools() {
  return (
    <Capsule>
      <CapButton icon="search" label="向知识库提问" onClick={focusAsk} />
    </Capsule>
  );
}
