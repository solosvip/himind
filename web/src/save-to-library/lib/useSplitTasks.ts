// 侧栏底下那块任务里拆解的几行：正在拆几条（都拆完了写正在归几条）、整队停住了、有几条没拆成、没归成；
// 点开的菜单从这里进进度窗口。知识库藏着时什么都没有。
import type { WindowShell } from '../../bridge';
import { useJobs } from '../../knowledge';
import type { DotState, MenuEntry } from '../../parts';
import { settingsFor, summary, type Summary } from './progress';
import { openProgress } from './saveStore';
import { useSeen } from './seen';

export interface SplitTasks {
  rows: readonly { state: DotState; text: string }[];
  /** 接在菜单里的几项；没有事时是空的 */
  menu: readonly MenuEntry[];
}

/** 现在在拆几条、归几条、停没停住、几条没成（用户还没看过的） */
export function useSplitSummary(shell: WindowShell, active = true): Summary {
  const asked = useJobs(shell, active);
  const seen = useSeen();
  return summary(asked?.phase === 'ready' ? asked.value : [], seen);
}

export function useSplitTasks(shell: WindowShell, openSettings: (tab: string) => void): SplitTasks {
  const { splitting, settling, paused, failed, unplaced } = useSplitSummary(shell, shell.later);
  const doing = splitting ? `正在拆解 ${splitting} 条` : settling ? `正在归入知识树 ${settling} 条` : null;
  const rows: SplitTasks['rows'] = [
    ...(doing ? [{ state: 'running' as const, text: doing }] : []),
    ...(paused ? [{ state: 'failed' as const, text: paused.state === 'settling' ? '归入知识树已暂停' : '拆解已暂停' }] : []),
    ...(failed.length ? [{ state: 'failed' as const, text: `${failed.length} 条拆解失败` }] : []),
    ...(unplaced.length ? [{ state: 'failed' as const, text: `${unplaced.length} 条未能归入知识树` }] : []),
  ];
  if (!rows.length) return { rows, menu: [] };
  // 整队停住了：和进度窗口里「前往设置」去同一页
  const tab = paused?.why ? settingsFor(paused.why) : null;
  return {
    rows,
    menu: [
      { kind: 'heading', label: paused?.why ?? rows.map((row) => row.text).join(' · ') },
      { label: '查看拆解进度', icon: 'book', onSelect: openProgress },
      ...(tab ? [{ label: `${tab}设置`, icon: 'gear' as const, onSelect: () => openSettings(tab) }] : []),
    ],
  };
}
