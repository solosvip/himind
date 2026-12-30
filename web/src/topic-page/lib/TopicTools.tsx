// 主题页工具栏右边那一组：星标、更多（改名、移动到…：分支里、别的主题下面；合并到…；以前写成一段段正文的，换成一行一件事的排法）。
import type { MouseEvent } from 'react';
import type { Topic, WindowShell } from '../../bridge';
import { useDirections, useTopic, useTree } from '../../knowledge';
import { kbPage, navReplace } from '../../nav';
import { CapButton, Capsule, openMenu, showToast } from '../../parts';
import { startEditing } from './editing';
import { nearbyOf } from './nearby';
import { pickParent } from './ParentPanel';
import { placeEntries } from './places';
import { hasProse } from './plan';
import { useChange, type Run } from './useChange';

/** 改完说一句，能撤回 */
function done(run: Run, message: string, turn: string) {
  showToast(message, { actions: [{ label: '撤回', onClick: () => void run({ op: 'undo', turn }) }] });
}

async function mergeMenu(shell: WindowShell, run: Run, topic: Topic, at: HTMLElement) {
  const others = await nearbyOf(shell, topic);
  if (!others.length) return showToast('附近没有别的主题可以合并', { icon: null });
  openMenu(
    at,
    [
      { kind: 'heading', label: `把「${topic.name}」合并到` },
      ...others.map((other) => ({
        label: other.name,
        onSelect: async () => {
          const result = await run({ op: 'merge', ids: [topic.id], into: other.id });
          if (!result.ok) return;
          navReplace(kbPage(['topic', other.id]));
          done(run, `已合并到「${other.name}」`, result.value.turn);
        },
      })),
    ],
    { align: 'end' },
  );
}

export function TopicTools({ shell, id }: { shell: WindowShell; id: string }) {
  const { topic } = useTopic(shell, id);
  const { tree } = useTree(shell);
  const { directions } = useDirections(shell);
  const run = useChange(shell);
  if (topic.phase !== 'ready') return null;
  const value = topic.value;
  const more = (event: MouseEvent<HTMLButtonElement>) => {
    const at = event.currentTarget;
    const moveTo = (to: string, place: string) => void run({ op: 'move', ids: [value.id], to })
      .then((result) => result.ok && done(run, `已移动到${place}`, result.value.turn));
    // 归在别的一页下面的，也能移回它那个分支里
    const spot = value.above.length ? undefined : value.path.at(-1)?.id;
    const branches = tree.phase === 'ready' ? placeEntries(tree.value.trunks, spot, (node) => moveTo(node.id, `「${node.name}」`)) : [];
    const under = () => pickParent(shell, at, value, (one) => moveTo(one.id, `「${one.name}」下面`));
    const move = branches.length ? [...branches, { kind: 'separator' as const }, { label: '别的主题下面', onSelect: under }] : [];
    // 每存一条自己读一遍开着，才有往下接着写的人
    const canLayOut = directions?.phase === 'ready' && directions.value.studies && hasProse(value);
    const layOut = () => void run({ op: 'layout', id: value.id }).then((result) => result.ok && done(run, '已换成新的排法', result.value.turn));
    const restore = () => void run({ op: 'reset', id: value.id, field: 'name' });
    openMenu(
      at,
      [
        { label: '改名', onSelect: () => startEditing({ kind: 'title', id: value.id }) },
        ...(value.editedFields.includes('name') ? [{ label: '恢复为 AI 写的名称', onSelect: restore }] : []),
        { label: '移动到', submenu: move, disabled: !move.length },
        { label: '合并到', onSelect: () => void mergeMenu(shell, run, value, at) },
        ...(canLayOut ? [{ kind: 'separator' as const }, { label: '换成新的排法', onSelect: layOut }] : []),
      ],
      { align: 'end' },
    );
  };
  return (
    <Capsule>
      <CapButton
        icon={value.starred ? 'starFill' : 'star'}
        tone="star"
        label={value.starred ? '取消星标' : '标星'}
        pressed={value.starred}
        onClick={() => void run({ op: 'star', id: value.id, on: !value.starred })}
      />
      <CapButton icon="more" label="更多" aria-haspopup="menu" onClick={more} />
    </Capsule>
  );
}
