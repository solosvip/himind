// 一件拆完、没拆成了，右下角说一句，点「查看」过去；一次存了几条的，全做完了说一句。开窗口时早就做完的不说。
import { useEffect, useRef } from 'react';
import type { ExtractJob, WindowShell } from '../../bridge';
import { jobsOf } from '../../knowledge';
import { showToast } from '../../parts';
import { createBatches } from './batches';
import { createHeld } from './held';
import { announcement, batchSaid, justFinished, type Announcement } from './progress';
import { openProgress } from './saveStore';
import { unsee } from './seen';
import { createStudied } from './studied';

/** 上回看到的每一件什么状态 */
const before = new Map<string, ExtractJob['state']>();
const batches = createBatches();

/**
 * 刚开始、刚重试的几件记成排着，再要一回进度：快得回话还没到就做完了的，也照样说一声。
 * 以前看过它没拆成的不算数了：这回再没成，侧栏照样红。
 */
export function expectJobs(shell: WindowShell, ids: readonly string[]) {
  for (const id of ids) before.set(id, 'queued');
  batches.add(ids);
  unsee(ids);
  jobsOf(shell).again();
}

export function useAnnounceDone(shell: WindowShell, openTopic: (id: string) => void) {
  const go = useRef(openTopic);
  go.current = openTopic;
  useEffect(() => {
    const jobs = jobsOf(shell);
    const say = (said: Announcement) =>
      showToast(said.text, {
        icon: said.failed ? 'alert' : 'check',
        actions: [{ label: '查看', onClick: () => (said.topic ? go.current(said.topic) : openProgress()) }],
      });
    const look = () => {
      const now = jobs.get();
      if (now.phase !== 'ready') return;
      for (const job of justFinished(before, now.value)) if (!batches.has(job.id)) say(announcement(job));
      for (const full of batches.settle(now.value)) {
        const said = batchSaid(full);
        if (said) say(said);
      }
      for (const job of now.value) before.set(job.id, job.state);
    };
    const leave = jobs.subscribe(look);
    look();
    // himind 自己读了一条收藏、写进了知识树
    const studied = createStudied(shell, (text, topic) => say({ text, topic, failed: false }));
    // 一次存入太多，等着确认读不读
    const decide = async (action: 'start' | 'skip') => {
      const done = await shell.study.act({ action });
      if (!done.ok) showToast(done.reason === 'offline' ? '无法连接后台，操作未完成' : done.message, { icon: 'alert' });
    };
    const held = createHeld(shell, (count) =>
      showToast(`新存入 ${count} 条，是否读取`, {
        icon: null,
        actions: [{ label: '不读取', onClick: () => void decide('skip') }, { label: '开始读取', onClick: () => void decide('start') }],
      }));
    return () => {
      leave();
      studied();
      held();
    };
  }, [shell]);
}
