// 依据栏最上面那一行：这一句的标记（能换）、类别、「已编辑」、更多（改这句、移到别的主题、恢复为 AI 写的内容）。
import type { MouseEvent } from 'react';
import type { Claim, ClaimMark, Ref } from '../../bridge';
import { Icon } from '../../icons';
import { openMenu, showToast } from '../../parts';
import { ClaimMarkIcon, MARK_WORDS, MARKS } from './ClaimMark';
import { startEditing, stopEditing, useEditing } from './editing';
import { Editor } from './Editor';
import type { Run } from './useChange';

/** page 是正看着的这一页（主题） */
export function ClaimTools({ claim, page, run, nearby }: { claim: Claim; page: string; run: Run; nearby(): Promise<Ref[]> }) {
  const editing = useEditing();
  const open = editing?.kind === 'claim' && editing.id === claim.id ? editing : null;
  // 类别和标记是同一个词（观点）时只写一遍
  const about = [claim.kind === MARK_WORDS[claim.mark] ? '' : claim.kind, claim.editedFields.length ? '已编辑' : ''].filter(Boolean).join(' · ');
  // 点的就是现在这个：不发出去，更新记录里不多一句没变化的话
  const setMark = (mark: ClaimMark) => {
    if (mark !== claim.mark) void run({ op: 'edit', id: claim.id, field: 'mark', text: mark });
  };
  const marks = (event: MouseEvent<HTMLButtonElement>) =>
    openMenu(
      event.currentTarget,
      MARKS.map((mark) => ({ label: MARK_WORDS[mark], checked: mark === claim.mark, radio: true, onSelect: () => setMark(mark) })),
    );
  const move = async (at: HTMLElement) => {
    const others = await nearby();
    if (!others.length) return showToast('附近没有别的主题', { icon: null });
    openMenu(
      at,
      others.map((other) => ({
        label: other.name,
        onSelect: async () => {
          const moved = await run({ op: 'move', ids: [claim.id], to: other.id, page });
          if (!moved.ok) return;
          showToast(`已移到「${other.name}」`, { actions: [{ label: '撤回', onClick: () => void run({ op: 'undo', turn: moved.value.turn }) }] });
        },
      })),
      { align: 'end' },
    );
  };
  // 照一行写的，改的是那一行的短句；别的页上的、整句，后台跟着改意思
  const said = claim.row && claim.short ? claim.short : claim.text;
  const more = (event: MouseEvent<HTMLButtonElement>) => {
    const at = event.currentTarget;
    openMenu(
      at,
      [
        { label: '改这句', onSelect: () => startEditing({ kind: 'claim', id: claim.id, base: said }) },
        { label: '移到别的主题', onSelect: () => void move(at) },
        ...claim.editedFields.map((field) => ({
          label: field === 'mark' ? '标记恢复为 AI 定的' : '恢复为 AI 写的内容',
          onSelect: () => void run({ op: 'reset', id: claim.id, field }),
        })),
      ],
      { align: 'end' },
    );
  };
  const base = open?.base ?? said;
  const save = async (text: string) => {
    if (text !== base) {
      const again = () => startEditing({ kind: 'claim', id: claim.id, draft: text, base });
      const short = claim.row && claim.short;
      const change = { op: 'edit', id: claim.id, text } as const;
      await run(short ? { ...change, to: page, field: 'short' } : { ...change, field: 'text' }, { label: '接着改', run: again });
    }
    stopEditing(claim.id);
  };
  return (
    <>
      <header data-mark={claim.mark}>
        <button type="button" className="tp-pick part-focus" aria-haspopup="menu" aria-label={`标记：${MARK_WORDS[claim.mark]}，换一个`} onClick={marks}>
          <ClaimMarkIcon mark={claim.mark} />
          <b>{MARK_WORDS[claim.mark]}</b>
        </button>
        <span>{about}</span>
        <button type="button" className="tp-claim-more part-focus" aria-haspopup="menu" aria-label="这一句的操作" onClick={more}>
          <Icon name="more" size="sm" />
        </button>
      </header>
      {open && <Editor value={open.draft ?? base} label="这句话" onSave={(text) => void save(text)} onCancel={() => stopEditing(claim.id)} />}
    </>
  );
}
