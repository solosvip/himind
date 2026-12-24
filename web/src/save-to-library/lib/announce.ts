// 一件拆完、没拆成了，右下角说一句，点「查看」过去。开窗口时早就做完的不说。
import { useEffect, useRef } from 'react';
import type { ExtractJob, WindowShell } from '../../bridge';
import { jobsOf } from '../../knowledge';
import { showToast } from '../../parts';
import { announcement, justFinished } from './progress';
import { openProgress } from './saveStore';

/** 上回看到的每一件什么状态 */
const before = new Map<string, ExtractJob['state']>();

/** 刚开始的几件记成排着，再要一回进度：快得回话还没到就做完了的，也照样说一声 */
export function expectJobs(shell: WindowShell, ids: readonly string[]) {
  for (const id of ids) before.set(id, 'queued');
  jobsOf(shell).again();
}

export function useAnnounceDone(shell: WindowShell, active: boolean, openTopic: (id: string) => void) {
  const go = useRef(openTopic);
  go.current = openTopic;
  useEffect(() => {
    if (!active) return;
    const jobs = jobsOf(shell);
    const look = () => {
      const now = jobs.get();
      if (now.phase !== 'ready') return;
      for (const job of justFinished(before, now.value)) {
        const said = announcement(job);
        showToast(said.text, {
          icon: job.state === 'failed' ? 'alert' : 'check',
          actions: [{ label: '查看', onClick: () => (said.topic ? go.current(said.topic) : openProgress()) }],
        });
      }
      for (const job of now.value) before.set(job.id, job.state);
    };
    const leave = jobs.subscribe(look);
    look();
    return leave;
  }, [shell, active]);
}
