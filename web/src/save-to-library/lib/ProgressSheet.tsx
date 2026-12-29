// 拆解进度的窗口：侧栏底下那一块、提示条的「查看」点开它。先列正在做的，再列没拆成的、做完的，没轮到的收成一行；
// 列出来过的没拆成、没归成的算看过，侧栏不再为它红着。
import { useEffect, useMemo, useRef, useSyncExternalStore } from 'react';
import type { WindowShell } from '../../bridge';
import { useJobs } from '../../knowledge';
import { Button, EmptyState, Sheet } from '../../parts';
import { JobRow } from './JobRow';
import { isRunning, isUnplaced, listing, restText } from './progress';
import { RestLine } from './RestLine';
import { closeProgress, progressOpen } from './saveStore';
import { markSeen } from './seen';
import { useSaveDirections } from './useSaveDirections';
import './saveSheet.css';

export function ProgressSheet({ shell, openSettings, openPage }: {
  shell: WindowShell;
  openSettings(tab: string): void;
  /** 去知识库的一页（长进的主题、待归类） */
  openPage(path: string[]): void;
}) {
  const open = useSyncExternalStore(progressOpen.subscribe, progressOpen.get);
  // 开过一回就一直订着：关上去的那几帧不空掉
  const opened = useRef(false);
  opened.current ||= open;
  const directions = useSaveDirections(shell, opened.current).list;
  const asked = useJobs(shell, opened.current);
  const jobs = asked?.phase === 'ready' ? asked.value : null;
  const list = useMemo(() => listing(jobs ?? []), [jobs]);
  useEffect(() => {
    if (open) markSeen(list.shown.filter((job) => job.state === 'failed' || isUnplaced(job)).map((job) => job.id));
  }, [open, list]);
  const nameOf = (id: string) => directions?.find((one) => one.id === id)?.thing ?? '已删除的方向';
  /** 关了窗口再过去 */
  const leave = (go: () => void) => {
    closeProgress();
    go();
  };
  // 全做完才写「完成」；还有排着、在做、停住的，说一句关了也接着做（和「整理备份」那扇窗一个说法）
  const all = !!jobs?.length && jobs.every((job) => job.state === 'done' && !job.unplaced);
  const left = !!jobs?.some(isRunning);
  const rest = restText(list);
  return (
    <Sheet
      open={open}
      onClose={closeProgress}
      title="拆解进度"
      width="narrow"
      foot={
        <>
          <span className="sheet-note">{left ? '关闭窗口后，拆解将在后台继续' : ''}</span>
          <Button variant={all ? 'primary' : 'secondary'} onClick={closeProgress}>
            {all ? '完成' : '关闭'}
          </Button>
        </>
      }
    >
      {jobs && !jobs.length && <EmptyState icon="book" title="还没有拆解任务" />}
      {asked?.phase === 'failed' && <EmptyState icon="alert" title={asked.offline ? '无法连接后台' : '无法读取进度'} note={asked.message} />}
      <ul className="save-jobs">
        {list.shown.map((job) => (
          <JobRow
            key={job.id}
            shell={shell}
            job={job}
            nameOf={nameOf}
            openSettings={(tab) => leave(() => openSettings(tab))}
            openTopic={(id) => leave(() => openPage(['topic', id]))}
            openWaiting={() => leave(() => openPage(['waiting']))}
          />
        ))}
        {rest && <RestLine shell={shell} text={rest} jobs={jobs ?? []} />}
      </ul>
    </Sheet>
  );
}
