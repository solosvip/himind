// 知识库往下走了几层时，工具栏的标题写成一条路：知识树 › 主干 › 分支，前面几段点一下回到那一层。
import { Fragment } from 'react';
import type { WindowShell } from '../../bridge';
import { Icon } from '../../icons';
import { useBranch } from '../../knowledge';
import { kbPage, navGo } from '../../nav';
import './knowledgeCrumbs.css';

export function KnowledgeCrumbs({ shell, id }: { shell: WindowShell; id: string }) {
  const { branch } = useBranch(shell, id);
  const page = branch.phase === 'ready' ? branch.value : null;
  return (
    <span className="tb-crumb">
      <button type="button" className="part-focus" onClick={() => navGo(kbPage(), { root: true })}>
        知识树
      </button>
      {page?.path.map((step) => (
        <Fragment key={step.id}>
          <Icon name="chevronR" size="sm" />
          <button type="button" className="part-focus" onClick={() => navGo(kbPage(['node', step.id]))}>
            {step.name}
          </button>
        </Fragment>
      ))}
      {page && (
        <>
          <Icon name="chevronR" size="sm" />
          <span aria-current="page">{page.node.name}</span>
        </>
      )}
    </span>
  );
}
