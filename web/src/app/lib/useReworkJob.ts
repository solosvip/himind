// 侧栏底部写重新整理 GitHub 项目的那一行（GitHub这条线第 16 张，TaskFoot 用）：整理着时写还剩几个，能暂停、继续；样本好了等用户去看；停住了写为什么。
import type { ProjectRework, ReworkRun, WindowShell } from '../../bridge';
import { showToast, type MenuEntry } from '../../parts';
import { countText } from '../../shared';
import type { Moving } from './useMoving';
import { useJobState } from './useJobState';

const read = (shell: WindowShell) => shell.rework.read();
const active = ({ run }: ProjectRework) => run !== null && run.phase !== 'done';

function said(run: ReworkRun): Pick<Moving, 'state' | 'text'> & { heading: string } {
  const rest = `还剩 ${countText(run.target - run.done, ' ')} 个`;
  if (run.phase === 'sampled') return { state: 'waiting', text: '重新整理的样本待查看', heading: '项目尚未更改，查看样本后再决定是否替换' };
  if (run.phase === 'paused') return { state: run.problem ? 'failed' : 'waiting', text: `重新整理已暂停，${rest}`, heading: run.problem ?? '可随时继续' };
  if (run.held) return { state: 'waiting', text: `重新整理等待继续，${rest}`, heading: run.held };
  const sampling = run.phase === 'sampling';
  return { state: 'running', text: `${sampling ? '正在整理样本' : '正在重新整理项目'}，${rest}`, heading: sampling ? '完成后可对比新旧内容' : '逐个整理并替换' };
}

export function useReworkJob(shell: WindowShell, openTab: (tab: string) => void): Moving | null {
  const [now, setNow] = useJobState(shell, read, active);
  if (!now?.run) return null;
  const { phase } = now.run, { state, text, heading } = said(now.run);
  const act = (action: 'pause' | 'proceed') =>
    void shell.rework.act({ action }).then((result) => {
      if (result.ok) setNow(result.value);
      else showToast(result.reason === 'offline' ? '无法连接后台，操作未完成' : result.message, { icon: 'alert' });
    });
  const turn: MenuEntry[] =
    phase === 'paused' ? [{ label: '继续', icon: 'play', onSelect: () => act('proceed') }]
    : phase === 'sampled' ? [] : [{ label: '暂停', icon: 'pause', onSelect: () => act('pause') }];
  const place = phase === 'sampled' ? ({ label: '查看样本', icon: 'eye' } as const) : ({ label: 'GitHub 设置', icon: 'gear' } as const);
  return {
    state, text,
    menu: [{ kind: 'heading', label: heading }, ...turn, { ...place, onSelect: () => openTab('GitHub') }],
  };
}
