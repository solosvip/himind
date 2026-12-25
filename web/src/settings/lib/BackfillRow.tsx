// 「下载媒体」那一组最下面一行（媒体下载第 02 张，规格用户故事 23、26、30）：说补下载现在怎样（backfillState.ts 算字）。
// 没在补：几张图片、几个视频未下载，带「立即下载」（照慢速补）；都下了写「已全部下载」；关着下载、又没在补时不显示。
// 在补：几件里下了几件，左边的进度圈，在下还是在等、还要多久，「暂停」「继续」。补到哪了由 MediaDownloadGroup 隔一会儿问一次。
import { useState } from 'react';
import type { Backfill, MediaChoice, Result, WindowShell } from '../../bridge';
import { Button, showToast, StatusMark } from '../../parts';
import { startBackfill } from './backfillPrompts';
import { ACTION_LABEL, backfillLine } from './backfillState';
import { isEmptyChoice } from './mediaDownload';
import type { RemoteHandle } from './useRemote';
import { valueOf } from './useRemote';

export function BackfillRow({ shell, online, backfill, choice }: {
  shell: WindowShell;
  online: boolean | null;
  backfill: RemoteHandle<Backfill>;
  /** 现在在下的那几样（立即下载补哪些来源的图片、视频）；空的是关着下载 */
  choice: MediaChoice;
}) {
  const [busy, setBusy] = useState(false);
  const state = valueOf(backfill.remote);
  const line = state ? backfillLine(state, !isEmptyChoice(choice), new Date()) : null;
  if (!line) return null;

  const act = async (run: () => Promise<Result<Backfill> | null>) => {
    setBusy(true);
    const result = await run();
    setBusy(false);
    if (!result) return;
    if (result.ok) backfill.set(result.value);
    else showToast(result.reason === 'offline' ? '无法连接后台，操作未完成' : `操作失败：${result.message}`, { icon: 'alert' });
  };
  const click = () => {
    if (line.action === 'start') void act(() => startBackfill(shell, choice));
    else void act(() => shell.backfill.pause(line.action === 'pause'));
  };

  return (
    <div className="set-row" data-two="" data-row="补下载" data-phase={state?.phase}>
      <StatusMark state={line.mark} value={line.progress ?? 0} label="补下载的进度" />
      <div className="set-text">
        <div className="set-label">{line.label}</div>
        <div className="set-desc" data-tone={line.tone}>
          {line.desc}
        </div>
      </div>
      {line.action && (
        <div className="set-end">
          <Button size="sm" busy={busy} disabled={online === false} onClick={click}>
            {ACTION_LABEL[line.action]}
          </Button>
        </div>
      )}
    </div>
  );
}
