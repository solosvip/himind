// 侧栏底下那块任务里拆解的几行：正在拆几条、整队停住了、有几条没拆成；点开的菜单从这里进进度窗口。知识库藏着时什么都没有。
import type { WindowShell } from '../../bridge';
import { useJobs } from '../../knowledge';
import type { DotState, MenuEntry } from '../../parts';
import { settingsFor, summary } from './progress';
import { openProgress } from './saveStore';
import { useSeen } from './seen';

export interface SplitTasks {
  rows: readonly { state: DotState; text: string }[];
  /** 接在菜单里的几项；没有事时是空的 */
  menu: readonly MenuEntry[];
}

export function useSplitTasks(shell: WindowShell, openSettings: (tab: string) => void): SplitTasks {
  const asked = useJobs(shell, shell.later);
  const seen = useSeen();
  const { running, paused, failed } = summary(asked?.phase === 'ready' ? asked.value : [], seen);
  const rows: SplitTasks['rows'] = [
    ...(running ? [{ state: 'running' as const, text: `正在拆解 ${running} 条` }] : []),
    ...(paused ? [{ state: 'failed' as const, text: '拆解已暂停' }] : []),
    ...(failed.length ? [{ state: 'failed' as const, text: `${failed.length} 条拆解失败` }] : []),
  ];
  if (!rows.length) return { rows, menu: [] };
  // 整队停住了：和进度窗口里「前往设置」去同一页
  const tab = paused === null ? null : settingsFor(paused);
  return {
    rows,
    menu: [
      { kind: 'heading', label: paused ?? rows.map((row) => row.text).join(' · ') },
      { label: '查看拆解进度', icon: 'book', onSelect: openProgress },
      ...(tab ? [{ label: `${tab}设置`, icon: 'gear' as const, onSelect: () => openSettings(tab) }] : []),
    ],
  };
}
