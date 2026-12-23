// 资料库页的「下载状态」一组：补下载现在怎样（BackfillRow），下面是没下成的图片——几张、各是什么原因，点「重试」都再下一次。
// 两样都没有要说的，整组不出现。
// 重试不等下完就回：按钮换成呼吸的小点、行里写还剩几张，隔一会儿问一次后台，下载停下来才算试完，试完右下角说结果。
// 后台没开时按钮点不了（点了也到不了后台）。
import { useEffect, useState } from 'react';
import type { Backfill, MediaChoice, WindowShell } from '../../bridge';
import { Button, showToast, StatusMark } from '../../parts';
import { backfillLine } from './backfillState';
import { BackfillRow } from './BackfillRow';
import { Group } from './Group';
import { isEmptyChoice } from './mediaDownload';
import { useRemote, valueOf, type RemoteHandle } from './useRemote';

/** 重试以后隔多久问一次下完没有 */
const RETRY_POLL = 1000;

export function DownloadStatus({ shell, online, backfill, choice }: {
  shell: WindowShell;
  online: boolean | null;
  backfill: RemoteHandle<Backfill>;
  /** 现在下哪几样；设置还没读回来是 null */
  choice: MediaChoice | null;
}) {
  const { remote, reload, set } = useRemote('下载', () => shell.settings.downloads(), { online });
  const [retrying, setRetrying] = useState(false);
  const downloads = valueOf(remote);
  const busy = retrying || downloads?.busy === true;

  // 重试着：隔一会儿问一次，下载停了就算试完
  useEffect(() => {
    if (!retrying) return;
    const timer = setInterval(() => void reload(), RETRY_POLL);
    return () => clearInterval(timer);
  }, [retrying, reload]);
  useEffect(() => {
    if (!retrying || !downloads || downloads.busy) return;
    setRetrying(false);
    showToast(downloads.failed === 0 ? '图片已全部下载' : `${downloads.failed} 张图片下载失败`, { icon: downloads.failed === 0 ? 'check' : 'alert' });
  }, [retrying, downloads]);

  const retry = async () => {
    const result = await shell.settings.retryDownloads();
    if (!result.ok) {
      showToast(result.reason === 'offline' ? '无法连接后台，重试未开始' : `重试失败：${result.message}`, { icon: 'alert' });
      return;
    }
    set(result.value);
    setRetrying(result.value.busy);
  };

  const line = valueOf(backfill.remote) && choice ? backfillLine(valueOf(backfill.remote)!, !isEmptyChoice(choice), new Date()) : null;
  const troubled = !!downloads && (downloads.failed > 0 || busy);
  if (!line && !troubled) return null;
  return (
    <Group title="下载状态" note="网络中断或原内容已删除时，图片可能下载失败；重新打开 himind 时会自动重试。" data-group="下载状态">
      {choice && <BackfillRow shell={shell} online={online} backfill={backfill} choice={choice} />}
      {troubled && (
        <div className="set-row" data-two="" data-row="重试">
          <StatusMark state={busy ? 'busy' : 'failed'} />
          <div className="set-text">
            <div className="set-label">{busy ? '正在重新下载' : `${downloads.failed} 张图片下载失败`}</div>
            <div className="set-desc">
              {busy
                ? downloads.waiting > 0 ? `剩余 ${downloads.waiting} 张` : '即将完成'
                : downloads.reasons.map(({ reason, count }) => `${reason} ${count} 张`).join('，')}
            </div>
          </div>
          <div className="set-end">
            <Button size="sm" busy={busy} disabled={online === false} onClick={() => void retry()}>
              重试
            </Button>
          </div>
        </div>
      )}
    </Group>
  );
}
