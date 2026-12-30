// 能改的一段：右边一颗「…」（改字、在下面添一段、恢复为 AI 写的内容、删除）；改的时候这一段原地变成框。
import type { MouseEvent, ReactNode } from 'react';
import type { Topic } from '../../bridge';
import { Icon } from '../../icons';
import { openMenu, showToast } from '../../parts';
import { startEditing, stopEditing, useEditing } from './editing';
import { fromDraft, placedAfter, toDraft } from './edits';
import type { Part } from './plan';
import { SheetEditor } from './sheet/SheetEditor';
import type { Run } from './useChange';

export function EditablePart({ part, topic, run, children }: { part: Part; topic: Topic; run: Run; children: ReactNode }) {
  const writing = useEditing('paragraph', part.id), adding = useEditing('add', part.id);
  const stored = topic.paragraphs.find((one) => one.id === part.id)!;
  const base = writing?.base ?? stored.text;
  const draft = toDraft(base);
  const again = (kind: 'paragraph' | 'add', typed: string) => ({ label: '接着改', run: () => startEditing({ kind, id: part.id, draft: typed, base }) });
  const save = async (typed: string) => {
    const text = fromDraft(typed, draft.refs);
    if (text !== base) await run({ op: 'edit', id: part.id, field: 'text', text }, again('paragraph', typed));
    stopEditing('paragraph', part.id);
  };
  const add = async (typed: string) => {
    const made = await run({ op: 'create', kind: 'paragraph', to: stored.facet ?? topic.id, text: typed }, again('add', typed));
    if (made.ok && made.value.id) await run({ op: 'order', ids: placedAfter(topic.paragraphs, part.id, made.value.id) }, undefined, made.value.turn);
    stopEditing('add', part.id);
  };
  const remove = async () => {
    const gone = await run({ op: 'remove', id: part.id });
    if (gone.ok) showToast('已删除这一段', { actions: [{ label: '撤回', onClick: () => void run({ op: 'undo', turn: gone.value.turn }) }] });
  };
  const menu = (event: MouseEvent<HTMLButtonElement>) =>
    openMenu(
      event.currentTarget,
      [
        { label: '编辑', onSelect: () => startEditing({ kind: 'paragraph', id: part.id, base: stored.text }) },
        { label: '在下面添加一段', onSelect: () => startEditing({ kind: 'add', id: part.id }) },
        ...(stored.ai ? [{ label: '恢复为 AI 写的内容', onSelect: () => void run({ op: 'reset' as const, id: part.id, field: 'text' }) }] : []),
        { kind: 'separator' },
        { label: '删除', danger: true, onSelect: () => void remove() },
      ],
      { align: 'end' },
    );
  const adder = adding && <SheetEditor at={adding} value="" label="新的一段" onSave={(typed) => void add(typed)} onCancel={() => stopEditing('add', part.id)} />;
  if (writing) {
    return (
      <>
        <div className="tp-part">
          <SheetEditor
            at={writing}
            value={draft.text}
            label="这一段的内容"
            note={draft.refs.length ? '〔1〕这类记号连着出处，删掉就断开' : undefined}
            onSave={(typed) => void save(typed)}
            onCancel={() => stopEditing('paragraph', part.id)}
          />
        </div>
        {adder}
      </>
    );
  }
  return (
    <div className="tp-edit">
      {children}
      <button type="button" className="tp-more part-focus" aria-label="这一段的操作" aria-haspopup="menu" onClick={menu}>
        <Icon name="more" size="sm" />
      </button>
      {adder}
    </div>
  );
}
