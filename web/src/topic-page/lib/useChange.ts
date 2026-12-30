// 主题页上改一样东西：改成了页面自己跟着变；没改成说一句，字留在原来的样子。
import { useCallback } from 'react';
import type { KnowledgeChange, Result, Changed, WindowShell } from '../../bridge';
import { changeKnowledge } from '../../knowledge';
import { showToast } from '../../parts';

type Again = { label: string; run(): void };
/** same：和这一回算同一步，⌘Z 一起撤 */
export type Run = (change: KnowledgeChange, again?: Again, same?: string) => Promise<Result<Changed>>;

export async function changeOne(shell: WindowShell, change: KnowledgeChange, again?: Again, same?: string): Promise<Result<Changed>> {
  const done = await changeKnowledge(shell, change, { with: same });
  if (!done.ok) {
    const message = done.reason === 'offline' ? '无法连接后台，未能保存' : `保存失败：${done.message}`;
    showToast(message, { icon: 'alert', actions: again ? [{ label: again.label, onClick: again.run }] : [] });
  }
  return done;
}

export function useChange(shell: WindowShell): Run {
  return useCallback((change, again, same) => changeOne(shell, change, again, same), [shell]);
}
