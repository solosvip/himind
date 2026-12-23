// 替换图上字下面那一行（备份整理第 10 张，照用户点过头的小样）：「从备份恢复」、点了「正在恢复」、硬盘没连上「连接「T7」后自动恢复」、
// 没成写原因加「重试」。extra 是同一行再放的（视频那一格的「在 X 上查看」），等着的时候不放。
import type { ReactNode } from 'react';
import type { DetailBackup } from '../../bridge';
import { Icon } from '../../icons';
import { Button } from '../../parts';
import { restoreItem, useRestoreLook } from './restore';
import { failedText, waitingText } from './restoreLook';
import './restore.css';

export function RestoreAction({ item, backup, extra }: { item: number; backup: DetailBackup; extra?: ReactNode }) {
  const look = useRestoreLook(item, backup);
  if (look.phase === 'waiting') {
    return (
      <span className="restore-note" role="status">
        <Icon name="clock" size="sm" />
        <span>{waitingText(look.places)}</span>
      </span>
    );
  }
  const busy = look.phase === 'busy';
  const failed = look.phase === 'failed';
  return (
    <>
      {failed && (
        <span className="restore-note" data-tone="error" role="status">
          <Icon name="alert" size="sm" />
          <span>{failedText(look.problem)}</span>
        </span>
      )}
      <span className="restore-actions">
        <Button size="sm" icon={failed ? 'retry' : 'download'} busy={busy} onClick={() => void restoreItem(item)}>
          {busy ? '正在恢复' : failed ? '重试' : '从备份恢复'}
        </Button>
        {extra}
      </span>
    </>
  );
}
