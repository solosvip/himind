// 把几份条目一起移出知识库：说一句、能撤销。有一份没成就全退回来，不留半截。
import type { WindowShell } from '../../bridge';
import { changeKnowledge } from '../../knowledge';
import { showToast } from '../../parts';

export async function removeEntries(shell: WindowShell, ids: readonly string[]): Promise<boolean> {
  const turns: string[] = [];
  /** 倒着退：后动的先退回去 */
  const back = async () => {
    for (const turn of [...turns].reverse()) {
      const done = await changeKnowledge(shell, { op: 'undo', turn });
      if (!done.ok) return void showToast(`无法撤销：${done.message}`, { icon: 'alert' });
    }
  };
  for (const id of ids) {
    const done = await changeKnowledge(shell, { op: 'remove', id }, { with: turns.at(-1) });
    if (done.ok) {
      turns.push(done.value.turn);
      continue;
    }
    await back();
    showToast(`无法移出知识库：${done.message}`, { icon: 'alert' });
    return false;
  }
  showToast('已移出知识库', { actions: [{ label: '撤销', onClick: () => void back() }] });
  return true;
}
