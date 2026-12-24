// 进度窗口里的一件：哪一条、现在在干什么、拆出了什么；停下、重试、看 AI 回了什么。
import { useState } from 'react';
import type { ExtractJob, Result, WindowShell } from '../../bridge';
import { Button, Disclosure, showToast, StatusDot, type DotState } from '../../parts';
import { isRunning, isStuck, resultLines, stateLine } from './progress';

const dotOf = (job: ExtractJob): DotState | null =>
  job.state === 'failed' || isStuck(job) ? 'failed' : job.state === 'queued' ? 'waiting' : isRunning(job) ? 'running' : null;

/** AI 回了话、读不懂的那一回：点开才去要 */
function Heard({ shell, job, direction, name }: { shell: WindowShell; job: string; direction: string; name: string }) {
  const [text, setText] = useState<string | null>(null);
  const [open, setOpen] = useState(false);
  const toggle = () => {
    setOpen(!open);
    if (text === null) void shell.extract.heard(job, direction).then((reply) => setText(reply.ok ? reply.value : reply.message));
  };
  return (
    <div className="save-heard">
      <Button size="sm" variant="plain" aria-expanded={open} onClick={toggle}>
        {open ? '收起' : '查看'} AI 的回复（{name}）
      </Button>
      {open && text !== null && <pre className="save-heard-text">{text}</pre>}
    </div>
  );
}

export function JobRow({ shell, job, nameOf, openSettings }: {
  shell: WindowShell;
  job: ExtractJob;
  nameOf(direction: string): string;
  openSettings(): void;
}) {
  const [busy, setBusy] = useState(false);
  const dot = dotOf(job);
  const act = async (call: () => Promise<Result<true>>) => {
    setBusy(true);
    const done = await call();
    setBusy(false);
    if (!done.ok) showToast(done.message, { icon: 'alert' });
  };
  const again = isStuck(job) || job.state === 'failed' || job.state === 'canceled';
  const lines = resultLines(job, nameOf);
  return (
    <li className="save-job" data-job={job.id} data-state={job.state}>
      <div className="save-job-head">
        <span className="save-job-title">{job.title}</span>
        {isRunning(job) && !isStuck(job) && (
          <Button size="sm" variant="plain" busy={busy} onClick={() => void act(() => shell.extract.cancel(job.id))}>
            停下
          </Button>
        )}
        {again && (
          <Button size="sm" variant="plain" busy={busy} onClick={() => void act(() => shell.extract.retry(job.id))}>
            重试
          </Button>
        )}
      </div>
      <p className="save-job-state" data-tone={dot === 'failed' ? 'error' : undefined}>
        {dot && <StatusDot state={dot} />}
        {stateLine(job, nameOf)}
        {isStuck(job) && job.why?.includes('设置') && (
          <Button size="sm" variant="plain" onClick={openSettings}>
            前往设置
          </Button>
        )}
      </p>
      {lines.length > 0 && (
        <ul className="save-job-results">
          {lines.map((line) => (
            <li key={line}>{line}</li>
          ))}
        </ul>
      )}
      {job.dropped.length > 0 && (
        <Disclosure label={`${job.dropped.length} 句与原文对不上，未收录`} className="save-dropped">
          <ul className="save-job-results">
            {job.dropped.map((one, at) => (
              <li key={at}>
                {one.text}
                <span className="save-dropped-why">{one.why}</span>
              </li>
            ))}
          </ul>
        </Disclosure>
      )}
      {job.missed.filter((one) => one.heard).map((one) => (
        <Heard key={one.direction} shell={shell} job={job.id} direction={one.direction} name={nameOf(one.direction)} />
      ))}
    </li>
  );
}
