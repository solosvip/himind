// 给知识树上的一处改名（主干、分支、下级分支、主题）：贴着它弹出来的小面板，一打开就选中原来的名字。
// ↩、点「保存」、点别处都存；「取消」和 Esc 不改。没存成留在原处，打的字不丢；点别处关掉时没存成的，提示条上能接着改。
import { useEffect, useRef, useState, type MouseEvent } from 'react';
import type { Ref, WindowShell } from '../../bridge';
import { Button, isComposing, openMenu, openPanel, showToast, TextInput } from '../../parts';
import { changeOne } from './useChange';
import './renamePanel.css';

/** 名字最多几个字：树上写不下更长的 */
const LONGEST = 60;

interface RenamePanelProps {
  node: Ref;
  draft?: string | undefined;
  /** 存成了回 true；left：面板已经关了 */
  onSave(name: string, left: boolean): Promise<boolean>;
  close(): void;
}

function RenamePanel({ node, draft, onSave, close }: RenamePanelProps) {
  const [text, setText] = useState(draft ?? node.name);
  const [busy, setBusy] = useState(false);
  // 已经存了、正在存、或者不要了：关掉的时候不再存一回
  const settled = useRef(false);
  const chosen = useRef(false);
  const latest = useRef({ text, onSave });
  latest.current = { text, onSave };
  const nameOf = (typed: string) => typed.replace(/\s+/g, ' ').trim();
  const name = nameOf(text);

  const cancel = () => {
    settled.current = true;
    close();
  };
  const save = async () => {
    if (busy || !name) return;
    if (name === node.name) return cancel();
    setBusy(true);
    settled.current = true;
    const saved = await onSave(name, false);
    setBusy(false);
    if (saved) close();
    else settled.current = false;
  };

  useEffect(() => {
    // 小面板在 document 上接住 Esc 就关了，这里抢在它前面记下「不要了」
    const key = (event: KeyboardEvent) => {
      if (event.key === 'Escape' && !isComposing(event)) settled.current = true;
    };
    window.addEventListener('keydown', key, true);
    return () => {
      window.removeEventListener('keydown', key, true);
      const typed = nameOf(latest.current.text);
      if (!settled.current && typed && typed !== node.name) void latest.current.onSave(typed, true);
    };
  }, [node.name]);

  return (
    <div className="rename-panel">
      <div className="rename-panel-h">
        改名<span>{node.name}</span>
      </div>
      <TextInput
        value={text}
        onChange={(event) => setText(event.target.value)}
        aria-label={`「${node.name}」的新名称`}
        maxLength={LONGEST}
        onFocus={(event) => {
          if (chosen.current) return;
          chosen.current = true;
          event.target.select();
        }}
        onKeyDown={(event) => {
          if (event.key !== 'Enter' || isComposing(event.nativeEvent)) return;
          event.preventDefault();
          void save();
        }}
      />
      <div className="rename-panel-foot">
        <Button size="sm" onClick={cancel}>
          取消
        </Button>
        <Button size="sm" variant="primary" busy={busy} disabled={!name} onClick={() => void save()}>
          保存
        </Button>
      </div>
    </div>
  );
}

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
  openPanel(at, (close) => <RenamePanel node={node} draft={draft} onSave={save} close={close} />, { align, label: '改名' });
}

/** 树上、分支页、侧栏里的一处点右键 */
export function openNodeMenu(shell: WindowShell, node: Ref, event: MouseEvent<HTMLElement>) {
  event.preventDefault();
  const target = event.currentTarget;
  openMenu({ x: event.clientX, y: event.clientY }, [{ label: '改名', icon: 'pencil', onSelect: () => openRename(shell, target, node) }], { target });
}
