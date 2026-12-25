// 侧栏底部写重做封面的那一行（GitHub这条线第 09 张，TaskFoot 用）：在画的时候写着，关掉项目、去别的页也看得到；
// 排着、还没发出去的只写几个，能一起取消（第 18 张）。没画成的写几个，点开看是哪个、为什么，点一个去那个项目，能都收起来。
import type { Redraws, WindowShell } from '../../bridge';
import type { MenuEntry } from '../../parts';
import { countText } from '../../shared';
import { cancelCovers, dismissCover, onCoverTouched } from './redrawCover';
import type { Moving } from './useMoving';
import { useJobState } from './useJobState';

const read = (shell: WindowShell) => shell.covers.redraws();
const active = ({ drawing, failed }: Redraws) => drawing.length + failed.length > 0;

export function useCoverJob(shell: WindowShell, open: (id: number) => void): Moving | null {
  const [now] = useJobState(shell, read, active, onCoverTouched);
  if (!now) return null;
  const { drawing, failed } = now;
  const clear = () => void Promise.all(failed.map((one) => dismissCover(shell, one.id)));
  const doing = drawing.length > 1 ? `正在重做 ${countText(drawing.length, ' ')} 个封面` : '正在重做封面';
  const lost = `${countText(failed.length, ' ')} 个封面未能重做`;
  const sent = drawing.filter((one) => !one.waiting), waiting = countText(drawing.length - sent.length, ' ');
  const menu: MenuEntry[] = [
    ...(drawing.length ? [{ kind: 'heading', label: '正在重做封面' } as const] : []),
    ...sent.map(({ id, name }) => ({ label: name, icon: 'image', onSelect: () => open(id) }) as const),
    ...(drawing.length > sent.length ? [{ label: `取消等待中的 ${waiting} 个`, icon: 'close', onSelect: () => void cancelCovers(shell) } as const] : []),
    ...(failed.length ? [{ kind: 'heading', label: '未能重做封面' } as const] : []),
    ...failed.map(({ id, name, problem }) => ({ label: name, icon: 'alert', detail: problem ?? undefined, onSelect: () => open(id) }) as const),
    ...(failed.length ? [{ label: '清除记录', icon: 'close', onSelect: clear } as const] : []),
  ];
  return { state: drawing.length ? 'running' : 'failed', text: drawing.length ? doing : lost, menu };
}
