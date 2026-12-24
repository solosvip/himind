// 进度窗口最下面那一行：排着的几件收在这里，右边能全部停掉。
import { useRef, useState } from 'react';
import type { ExtractJob, WindowShell } from '../../bridge';
import { Button, showToast } from '../../parts';
import { stopQueued } from './stopQueued';

export function RestLine({ shell, count, jobs }: { shell: WindowShell; count: number; jobs: readonly ExtractJob[] }) {
  const latest = useRef(jobs);
  latest.current = jobs;
  const [busy, setBusy] = useState(false);
  const stop = async () => {
    setBusy(true);
    const failed = await stopQueued(
      () => latest.current,
      async (id) => (await shell.extract.cancel(id)).ok,
    );
    setBusy(false);
    if (failed) showToast(`有 ${failed} 条未能停止`, { icon: 'alert' });
  };
  return (
    <li className="save-job-rest">
      <span>还有 {count} 条在排队</span>
      <Button size="sm" variant="plain" busy={busy} onClick={() => void stop()}>
        全部停止
      </Button>
    </li>
  );
}
