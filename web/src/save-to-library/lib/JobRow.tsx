// 进度窗口里的一件：哪一条、现在在干什么、拆出了什么；停止、重试（没拆成的、没归入知识树的）、看 AI 回了什么。
// 长进了哪个主题、几句待归类那两种行点得过去。
import { useState } from 'react';
import type { ExtractJob, Result, WindowShell } from '../../bridge';
import { Icon } from '../../icons';
import { Button, Disclosure, showToast, StatusDot, type DotState } from '../../parts';
import { LeafMark } from '../../strands';
import { expectJobs } from './announce';
import { isRunning, isStuck, isWaiting, resultLines, settingsFor, stateLine, type ResultLine } from './progress';

const dotOf = (job: ExtractJob): DotState | null =>
  job.state === 'failed' || isStuck(job) ? 'failed' : isWaiting(job) ? 'waiting' : isRunning(job) ? 'running' : null;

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

/** 进度窗口里点得过去的、点不过去的几种结果 */
function Result({ line, openTopic, openWaiting }: { line: ResultLine; openTopic(id: string): void; openWaiting(): void }) {
  if (line.kind === 'note') return <li className="save-job-note" data-tone={line.error && 'error'}>{line.text}</li>;
  const topic = line.kind === 'topic';
  return (
    <li>
      <button type="button" className="save-go part-focus" data-go={line.kind} onClick={() => (topic ? openTopic(line.id) : openWaiting())}>
        {topic ? <LeafMark className="save-leaf" /> : <Icon name="inbox" />}
        <span className="save-go-name">{topic ? line.name : `${line.count} 句待归类`}</span>
        {topic && <span className="save-go-note">{line.did}</span>}
      </button>
    </li>
  );
}

export function JobRow({ shell, job, nameOf, openSettings, openTopic, openWaiting }: {
  shell: WindowShell;
  job: ExtractJob;
  nameOf(direction: string): string;
  openSettings(tab: string): void;
  openTopic(id: string): void;
  openWaiting(): void;
}) {
  const [busy, setBusy] = useState(false);
  const dot = dotOf(job);
  const act = async (call: () => Promise<Result<true>>) => {
    setBusy(true);
    const done = await call();
    setBusy(false);
    if (!done.ok) showToast(done.message, { icon: 'alert' });
    return done.ok;
  };
  const retry = async () => {
    if (await act(() => shell.extract.retry(job.id))) expectJobs(shell, [job.id]);
  };
  const again = isStuck(job) || job.state === 'failed' || job.state === 'canceled' || (job.state === 'done' && job.unplaced !== null);
  const lines = resultLines(job, nameOf);
  return (
    <li className="save-job" data-job={job.id} data-state={job.state}>
      <div className="save-job-head">
        <span className="save-job-title">{job.title}</span>
        {isRunning(job) && !isStuck(job) && (
          <Button size="sm" variant="plain" busy={busy} onClick={() => void act(() => shell.extract.cancel(job.id))}>
            停止
          </Button>
        )}
        {again && (
          <Button size="sm" variant="plain" busy={busy} onClick={() => void retry()}>
            重试
          </Button>
        )}
      </div>
      <p className="save-job-state" data-tone={dot === 'failed' ? 'error' : undefined}>
        {dot && <StatusDot state={dot} />}
        {stateLine(job, nameOf)}
        {isStuck(job) && (
          <Button size="sm" variant="plain" onClick={() => openSettings(settingsFor(job.why ?? ''))}>
            前往设置
          </Button>
        )}
      </p>
      {lines.length > 0 && (
        <ul className="save-job-results">
          {lines.map((line, at) => (
            <Result key={at} line={line} openTopic={openTopic} openWaiting={openWaiting} />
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
