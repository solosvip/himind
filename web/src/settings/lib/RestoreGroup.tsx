// 设置「备份」里的「从备份还原」一组（第 1 段第 30 张工单）：一行说现在到哪一步（restoreState.ts），带进度条和按钮——
// 能还原时「从备份还原」弹窗口（RestoreSheet）；下文件、核对时「暂停」「接着下」。
// useRestore 隔一会儿问一次还原到哪了（正在还原时每秒一次）；看到拿回的数据库换上了（从拿回数据库、后台重开到了下文件以后），
// 整页重开一次，列表、侧栏、设置都换成拿回来的，开起来还落在设置「备份」这一页。
import { useEffect, useRef, useState, type ReactNode } from 'react';
import type { Restore, RestorePhase, WindowShell } from '../../bridge';
import { navReload } from '../../nav';
import { Button, showToast, StatusMark } from '../../parts';
import { Group } from './Group';
import { RestoreSheet } from './RestoreSheet';
import { isRestoring, restoreLine } from './restoreState';
import { KEEP_NOTE } from './scheduleText';
import { settingsTab } from './settingsHome';
import { isPast, useRemote, valueOf } from './useRemote';

const POLL_RUNNING = 1000;
const POLL_IDLE = 5000;
/** 数据库还没换上的两步：从这两步到了后面几步，就是后台换上了拿回来的数据库 */
const BEFORE_SWAP: readonly RestorePhase[] = ['database', 'restart'];

export function useRestore(shell: WindowShell, online: boolean | null) {
  const [fast, setFast] = useState(false);
  const { remote, set } = useRemote('还原', () => shell.backup.restore.state(), { online, every: fast ? POLL_RUNNING : POLL_IDLE });
  const restore = valueOf(remote);
  const was = useRef<RestorePhase | undefined>(undefined);
  useEffect(() => {
    if (!restore) return;
    setFast(isRestoring(restore));
    if (isPast(remote)) return;
    const before = was.current;
    was.current = restore.phase;
    if (before && BEFORE_SWAP.includes(before) && !BEFORE_SWAP.includes(restore.phase) && restore.phase !== 'failed') navReload(settingsTab('备份'));
  }, [restore, remote]);
  return { restore, set };
}

export function RestoreGroup({ restore, shell, off, onChange, children }: {
  restore: Restore | undefined;
  shell: WindowShell;
  off: boolean;
  onChange(restore: Restore): void;
  /** 排在前面的一行：历史版本 */
  children?: ReactNode;
}) {
  const [sheet, setSheet] = useState(false);
  const [pausing, setPausing] = useState(false);
  const line = restore ? restoreLine(restore, new Date()) : null;
  const pause = async (paused: boolean) => {
    setPausing(true);
    const result = await shell.backup.restore.pause(paused);
    setPausing(false);
    if (!result.ok) return showToast(result.reason === 'offline' ? '无法连接后台，操作未完成' : `操作失败：${result.message}`, { icon: 'alert' });
    onChange(result.value);
  };
  const action = line?.action;
  return (
    <>
      <Group title="还原" note={`${KEEP_NOTE}从备份还原：更换 Mac 时使用，先还原列表和设置，再从新到旧下载收藏中的文件。`} data-group="从备份还原">
      {children}
      <div className="set-row" data-two="" data-row="从备份还原" data-phase={restore?.phase}>
        {line && line.mark !== 'idle' && <StatusMark state={line.mark} value={line.progress ?? 0} label="还原的进度" />}
        <div className="set-text">
          <div className="set-label">{line?.label ?? '正在读取'}</div>
          {line && (
            <div className="set-desc" data-tone={line.tone}>
              {line.desc}
            </div>
          )}
        </div>
        {action && (
          <div className="set-end">
            {action === 'start' ? (
              <Button size="sm" variant={restore?.blocked ? 'secondary' : 'primary'} disabled={off || !!restore?.blocked} onClick={() => setSheet(true)}>
                还原
              </Button>
            ) : (
              <Button size="sm" busy={pausing} disabled={off} onClick={() => void pause(action === 'pause')}>
                {action === 'pause' ? '暂停' : '继续下载'}
              </Button>
            )}
          </div>
        )}
      </div>
      </Group>
      <RestoreSheet
        open={sheet}
        shell={shell}
        onClose={() => setSheet(false)}
        onStarted={(next) => {
          setSheet(false);
          onChange(next);
        }}
      />
    </>
  );
}
