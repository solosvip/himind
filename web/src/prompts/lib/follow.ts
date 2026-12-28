// 点了「整理提示词」以后跟着这几条，全有了结果说一句，整理出来了的带一颗「查看」。后台每走一步都说这条收藏变了，听到了再问走到哪了。
// 中间停下来等的（模型忙、过一会儿再来）也说一声，同一个原因只说一遍。窗口关了就不跟了。
import type { Gathering, PromptsApi, WindowShell } from '../../bridge';
import { showToast } from '../../parts';
import { heldText, outcome } from './outcome';

/** 每一条现在归哪一批跟着：又点了一回的归新的那一批，免得说两遍 */
const owners = new Map<number, object>();

type Heard = Pick<WindowShell, 'subscribe'> & { prompts: Pick<PromptsApi, 'gathering'> };

/** onView：点了「查看」，看这几条收藏里整理出来的 */
export function follow(shell: Heard, ids: readonly number[], onView: (items: number[]) => void): void {
  const batch = {}, left = new Set(ids), results: Gathering[] = [], made: number[] = [];
  let held: string | null = null;
  for (const id of ids) owners.set(id, batch);

  const settle = (id: number, result: Gathering | null) => {
    left.delete(id);
    if (owners.get(id) === batch) owners.delete(id);
    if (result) results.push(result);
    if (result?.made) made.push(id);
    if (left.size) return;
    stop();
    if (!results.length) return;
    const { text, icon } = outcome(results);
    showToast(text, { icon, ...(made.length && { actions: [{ label: '查看', onClick: () => onView(made) }] }) });
  };
  const look = async (id: number) => {
    const reply = await shell.prompts.gathering(id);
    if (!left.has(id)) return;
    // 归别的批了；收藏删了、不用这个功能了
    if (owners.get(id) !== batch || (!reply.ok && reply.reason === 'gone')) return settle(id, null);
    if (!reply.ok) return;
    const now = reply.value;
    if (now.phase === 'done' || now.phase === 'failed') return settle(id, now);
    if (now.phase !== 'waiting' || !now.problem || now.problem === held) return;
    held = now.problem;
    showToast(heldText(now.problem), { icon: 'info' });
  };
  const stop = shell.subscribe((event) => {
    const changed = event.type === 'changed' ? event.ids : event.type === 'agent' && event.online ? null : [];
    for (const id of [...left]) if (!changed || changed.includes(id)) void look(id);
  });
  // 开始听以前就走完了的
  for (const id of ids) void look(id);
}
