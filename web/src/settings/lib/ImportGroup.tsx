// 设置「资料库」里的「导入旧推文」一组（第 1 段第 35 张工单）：一行说现在导到哪了（importState.ts），带进度条和按钮——
// 「导入旧推文」叫外框弹面板选旧库文件（twitter.db），选了就叫后台开始导；正在导时「暂停」「接着导」。
// 正在导时每秒问一次导到哪了，别的时候不问（只在进来时问一次）。
// 这一组在设置「高级」里（待定第 37 张）；「资料库」里也放一份 onlyRunning 的：正在导（含暂停着）时才出来，别的时候什么都不画。
import { useEffect, useState } from 'react';
import type { WindowShell } from '../../bridge';
import { Button, showToast, StatusMark } from '../../parts';
import { Group } from './Group';
import { importLine } from './importState';
import { useRemote, valueOf } from './useRemote';

const POLL_RUNNING = 1000;

export function ImportGroup({ shell, online, onlyRunning = false }: { shell: WindowShell; online: boolean | null; onlyRunning?: boolean }) {
  const [running, setRunning] = useState(false);
  const { remote, set } = useRemote('导入旧推文', () => shell.oldTweets.state(), { online, every: running ? POLL_RUNNING : undefined });
  const state = valueOf(remote);
  const [busy, setBusy] = useState(false);
  useEffect(() => setRunning(state?.phase === 'running' && !state.paused), [state]);
  const line = state ? importLine(state) : null;
  const off = online === false;
  if (onlyRunning && state?.phase !== 'running') return null;

  const failed = (result: { reason?: string; message: string }) =>
    showToast(result.reason === 'offline' ? '无法连接后台，操作未完成' : `操作失败：${result.message}`, { icon: 'alert' });

  const start = async () => {
    setBusy(true);
    const picked = await shell.oldTweets.pick();
    if (!picked.ok) {
      setBusy(false);
      return failed(picked);
    }
    if (picked.value === null) return setBusy(false);
    const result = await shell.oldTweets.start(picked.value);
    setBusy(false);
    if (!result.ok) return failed(result);
    set(result.value);
  };
  const pause = async (paused: boolean) => {
    setBusy(true);
    const result = await shell.oldTweets.pause(paused);
    setBusy(false);
    if (!result.ok) return failed(result);
    set(result.value);
  };

  return (
    <Group title="导入旧推文" note="将旧的推文保存服务中的推文导入 himind，效果与使用插件保存相同。图片和头像暂不下载，仅记录原地址：头像在导入完成后逐步补全，图片可在「收集」的「下载状态」中点「立即下载」。旧数据库仅供读取，不会修改或移动。" data-group="导入旧推文">
      <div className="set-row" data-two="" data-row="导入旧推文" data-phase={state?.phase}>
        {line && line.mark !== 'idle' && <StatusMark state={line.mark} value={line.progress ?? 0} label="导入的进度" />}
        <div className="set-text">
          <div className="set-label">{line?.label ?? (remote.state === 'error' ? `无法读取：${remote.message}` : '正在读取')}</div>
          {line && (
            <div className="set-desc" data-tone={line.tone}>
              {line.desc}
            </div>
          )}
        </div>
        {line && (
          <div className="set-end">
            {line.action === 'start' ? (
              <Button size="sm" busy={busy} disabled={off} onClick={() => void start()}>
                导入
              </Button>
            ) : (
              <Button size="sm" busy={busy} disabled={off} onClick={() => void pause(line.action === 'pause')}>
                {line.action === 'pause' ? '暂停' : '继续导入'}
              </Button>
            )}
          </div>
        )}
      </div>
    </Group>
  );
}
