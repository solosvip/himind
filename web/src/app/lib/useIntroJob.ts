// 侧栏底部写 GitHub 项目介绍的那一行（GitHub这条线第 08 张，TaskFoot 用）：补写以前存的时写还剩几个，能停；停住了写出来，点开看为什么、能重试。
// 新收的一两个自己写着，不占这一行。
import type { IntrosAction, ProjectIntros, WindowShell } from '../../bridge';
import { showToast } from '../../parts';
import { heldText, stoppedText } from '../../settings';
import { countText } from '../../shared';
import type { Moving } from './useMoving';
import { useJobState } from './useJobState';

const read = (shell: WindowShell) => shell.intros.read();
const active = (now: ProjectIntros) => now.filling > 0 || (now.waiting > 0 && now.stopped !== null);

export function useIntroJob(shell: WindowShell, openTab: (tab: string) => void): Moving | null {
  const [now, setNow] = useJobState(shell, read, active);
  if (!now) return null;
  const act = (action: IntrosAction) =>
    void shell.intros.act(action).then((result) => {
      if (result.ok) setNow(result.value);
      else showToast(result.reason === 'offline' ? '无法连接后台，操作未完成' : result.message, { icon: 'alert' });
    });
  const at = new Date(), why = now.stopped ? stoppedText(now.stopped, now.until, at) : now.held && heldText(now.held, now.until, at);
  const rest = `还剩 ${countText(now.waiting, ' ')} 个`;
  const stop = { label: now.stopped ? '取消生成' : '停止生成', icon: 'close', onSelect: () => act('stop') } as const;
  return {
    state: now.stopped ? 'failed' : now.held ? 'waiting' : 'running',
    text: now.stopped ? `项目介绍已停止生成，${rest}` : now.held ? `项目介绍等待生成，${rest}` : `正在生成项目介绍，${rest}`,
    menu: [
      { kind: 'heading', label: why || '逐个生成 GitHub 项目的中文介绍' },
      ...(now.stopped ? [{ label: '重试', icon: 'retry', onSelect: () => act('retry') } as const] : []),
      ...(now.filling ? [stop] : []),
      { label: 'AI 功能设置', icon: 'gear', onSelect: () => openTab('AI 功能') },
    ],
  };
}
