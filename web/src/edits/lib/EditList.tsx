// 助手改过的都列在一起的那一页，新的在前，按哪天分开：做了什么、用户当时说的那句、改了几处。点一批看它一处处改了什么。一批都没有时说清怎么让助手改。
import { useEffect, useRef } from 'react';
import type { EditSummary, WindowShell } from '../../bridge';
import { Icon } from '../../icons';
import { Failed } from '../../library';
import { editPage, navGo } from '../../nav';
import { Button, EmptyState, StatusDot, useKeptScroll } from '../../parts';
import { daysOf, DOING, resultText } from './batchText';
import { editsData, useEdits } from './editsData';
import './editList.css';

export const KIND_ICONS = { sort: 'grid', change: 'pencil', check: 'cat-checklist' } as const;

export interface EditListProps {
  shell: WindowShell;
  /** 叫开底下的框 */
  onAsk(): void;
}

export function EditList({ shell, onAsk }: EditListProps) {
  const { status, message, batches } = useEdits(shell), data = editsData(shell), box = useRef<HTMLDivElement>(null);
  useEffect(() => data.whole(), [data]);
  useKeptScroll(box, batches.length ? 'edits' : null);
  if (status === 'loading') return null;
  if (status !== 'ready') return <Failed title="无法读取改动" offline={status === 'offline'} message={message ?? ''} again={() => void data.again()} />;
  if (!batches.length) {
    return (
      <EmptyState icon="pencil" title="还没有改动" note="助手可以整理分类、标星，修改知识库和提示词，例如「把没分类的归一下」「给讲剪辑的都标星」。改过的内容记录在这里，每一处都可以撤销。">
        <Button variant="primary" onClick={onAsk}>告诉助手</Button>
      </EmptyState>
    );
  }
  return (
    <div className="ed-list-page" ref={box}>
      {daysOf(batches, new Date()).map(({ name, batches: its }) => (
        <section key={name} aria-label={name}>
          <h2>{name}</h2>
          <ul>{its.map((one) => <li key={one.id}><Row one={one} /></li>)}</ul>
        </section>
      ))}
    </div>
  );
}

function Row({ one }: { one: EditSummary }) {
  const { id, kind, title, said, state } = one;
  return (
    <button type="button" className="ed-batch part-focus" data-batch={id} onClick={() => navGo(editPage(id))}>
      <Icon name={KIND_ICONS[kind]} size="md" />
      <span data-content="">
        <b>{title}</b>
        {said && <small>{said}</small>}
      </span>
      <em>{state === 'running' ? <><StatusDot state="running" />{DOING[kind]}</> : resultText(one)}</em>
    </button>
  );
}
