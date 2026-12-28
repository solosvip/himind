// 给知识树上的一处改名（主干、分支、下级分支、主题）：贴着它弹出来的小面板（parts 的 NamePanel）。点别处关掉时没存成的，提示条上能接着改。
import type { MouseEvent } from 'react';
import type { Ref, WindowShell } from '../../bridge';
import { openMenu, openNamePanel, showToast } from '../../parts';
import { changeOne } from './useChange';

/** 名字最多几个字：树上写不下更长的 */
const LONGEST = 60;

/** 贴着 at 打开；改成了说一句，能撤回 */
export function openRename(shell: WindowShell, at: HTMLElement, node: Ref, { align = 'start', draft }: { align?: 'start' | 'end'; draft?: string } = {}) {
  const save = async (name: string, left: boolean) => {
    const reopen = { label: '接着改', run: () => openRename(shell, at, node, { align, draft: name }) };
    const done = await changeOne(shell, { op: 'edit', id: node.id, field: 'name', text: name }, left && at.isConnected ? reopen : undefined);
    if (!done.ok) return false;
    const undo = () => void changeOne(shell, { op: 'undo', turn: done.value.turn });
    showToast(`已改名为「${name}」`, { actions: [{ label: '撤回', onClick: undo }] });
    return true;
  };
  openNamePanel(at, { title: '改名', name: node.name, draft, label: `「${node.name}」的新名称`, longest: LONGEST, align, onSave: save });
}

/** 树上、分支页、侧栏里的一处点右键 */
export function openNodeMenu(shell: WindowShell, node: Ref, event: MouseEvent<HTMLElement>) {
  event.preventDefault();
  const target = event.currentTarget;
  openMenu({ x: event.clientX, y: event.clientY }, [{ label: '改名', icon: 'pencil', onSelect: () => openRename(shell, target, node) }], { target });
}
