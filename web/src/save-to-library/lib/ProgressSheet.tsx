// 拆解进度的窗口：侧栏底下那一块、提示条的「查看」点开它。新的在前；打开过就算看过没拆成的那几件，侧栏不再红着。
import { useEffect, useSyncExternalStore } from 'react';
import type { WindowShell } from '../../bridge';
import { useJobs } from '../../knowledge';
import { Button, EmptyState, Sheet } from '../../parts';
import { JobRow } from './JobRow';
import { closeProgress, progressOpen } from './saveStore';
import { markSeen } from './seen';
import { useSaveDirections } from './useSaveDirections';
import './saveSheet.css';

/** 最多列几件：更早的做完了的不占地方 */
const SHOWN = 20;

export function ProgressSheet({ shell, openSettings }: {
  shell: WindowShell;
  openSettings(): void;
}) {
  const open = useSyncExternalStore(progressOpen.subscribe, progressOpen.get);
  const directions = useSaveDirections(shell, open);
  const asked = useJobs(shell, open);
  const jobs = asked?.phase === 'ready' ? asked.value : null;
  useEffect(() => {
    if (open && jobs) markSeen(jobs.filter((job) => job.state === 'failed').map((job) => job.id));
  }, [open, jobs]);
  const nameOf = (id: string) => directions?.find((one) => one.id === id)?.name ?? '已删除的方向';
  const settings = () => {
    closeProgress();
    openSettings();
  };
  return (
    <Sheet
      open={open}
      onClose={closeProgress}
      title="拆解进度"
      width="narrow"
      foot={
        <Button variant="primary" onClick={closeProgress}>
          完成
        </Button>
      }
    >
      {jobs && !jobs.length && <EmptyState icon="book" title="还没有拆解任务" />}
      {asked?.phase === 'failed' && <EmptyState icon="alert" title={asked.offline ? '无法连接后台' : '无法读取进度'} note={asked.message} />}
      <ul className="save-jobs">
        {jobs?.slice(0, SHOWN).map((job) => (
          <JobRow key={job.id} shell={shell} job={job} nameOf={nameOf} openSettings={settings} />
        ))}
      </ul>
    </Sheet>
  );
}
