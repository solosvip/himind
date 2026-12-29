// 条目页工具栏右边：上一条、下一条；星标、更多（改标题和摘要、重新拆解、移出知识库）。
import { useRef } from 'react';
import type { Direction, Entry, IdeaState, SourceItem, WindowShell } from '../../bridge';
import { changeKnowledge, neighbours, useDirections, useEntry, useEntryList } from '../../knowledge';
import { kbPage, navBack, navReplace } from '../../nav';
import { CapButton, Capsule, openMenu, showToast } from '../../parts';
import { useKeyText } from '../../shortcuts';
import { setEditing } from './editing';

export const turnTo = (id: string) => navReplace(kbPage(['entry', id]));

/** 能不能照现在的说明重新拆一回：原来那条收藏还在，这个方向还开着 */
export const canResplit = (entry: Entry, direction: Direction | undefined) => entry.item.state === 'here' && !!direction?.on;

/** 重新拆解要开的小窗归上层：这里只说是哪条收藏、哪个方向 */
export type Resplit = (item: SourceItem, direction: string) => void;

async function remove(shell: WindowShell, entry: Entry): Promise<void> {
  const done = await changeKnowledge(shell, { op: 'remove', id: entry.id });
  if (!done.ok) return void showToast(`无法移出知识库：${done.message}`, { icon: 'alert' });
  navBack();
  const undo = () => void changeKnowledge(shell, { op: 'undo', turn: done.value.turn });
  showToast('已移出知识库', { actions: [{ label: '撤销', onClick: undo }] });
}

async function star(shell: WindowShell, entry: Entry): Promise<void> {
  const done = await changeKnowledge(shell, { op: 'star', id: entry.id, on: !entry.starred });
  if (!done.ok) showToast(`无法${entry.starred ? '取消星标' : '标星'}：${done.message}`, { icon: 'alert' });
}

/** 前后两条照那个方向的列表：要先有那一份（从主题页直接进来的也翻得动）。选题照打开它时是哪一种要：看着看着标成写过了，还照原来那张列表换 */
function Turn({ shell, entry, grouped }: { shell: WindowShell; entry: Entry; grouped: boolean }) {
  const opened = useRef<{ id: string; state: IdeaState | undefined }>(null);
  if (opened.current?.id !== entry.id) opened.current = { id: entry.id, state: entry.idea?.state };
  useEntryList(shell, entry.direction.id, grouped, opened.current.state);
  const { prev, next } = neighbours(shell, entry.direction.id, entry.id);
  const key = useKeyText();
  return (
    <Capsule>
      <CapButton icon="up" label="上一条" shortcut={key('prev')} disabled={!prev} onClick={() => prev && turnTo(prev)} />
      <CapButton icon="down" label="下一条" shortcut={key('next')} disabled={!next} onClick={() => next && turnTo(next)} />
    </Capsule>
  );
}

export function EntryTools({ shell, id, onResplit }: { shell: WindowShell; id: string; onResplit: Resplit }) {
  const { entry } = useEntry(shell, id);
  const { directions } = useDirections(shell);
  if (entry.phase !== 'ready' || directions?.phase !== 'ready') return null;
  const value = entry.value;
  const direction = directions.value.directions.find((one) => one.id === value.direction.id);
  const more = (event: { currentTarget: HTMLElement }) =>
    openMenu(
      event.currentTarget,
      [
        { label: '改标题', onSelect: () => setEditing({ id, field: 'title' }) },
        { label: '改摘要', onSelect: () => setEditing({ id, field: 'summary' }) },
        ...(canResplit(value, direction) ? [{ label: '重新拆解', onSelect: () => onResplit(value.item, value.direction.id) }] : []),
        { kind: 'separator' },
        { label: '移出知识库', danger: true, onSelect: () => void remove(shell, value) },
      ],
      { align: 'end' },
    );
  return (
    <>
      {direction && <Turn shell={shell} entry={value} grouped={direction.use === 'copy' || direction.use === 'read' || direction.use === 'open'} />}
      <Capsule>
        <CapButton
          icon={value.starred ? 'starFill' : 'star'}
          tone="star"
          label={value.starred ? '取消星标' : '标星'}
          pressed={value.starred}
          onClick={() => void star(shell, value)}
        />
        <CapButton icon="more" label="更多" aria-haspopup="menu" onClick={more} />
      </Capsule>
    </>
  );
}
