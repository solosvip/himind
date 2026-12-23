// 一个备份的地方里有哪几份（历史版本，第 1 段第 29 张工单；照新原型 设置.js 的 versions）。
// 每打开一回问一次后台（后台跑 restic snapshots；服务器、对象存储要连一下，所以先写「正在读」）；新的在前，每份写什么时候、那时候一共多少文件多大。
// 读不到时说为什么（外接硬盘没连上、服务器连不上），点「再试一次」。从哪一份还原是第 30 张的事，这里先只看。
import { useCallback, useEffect, useState } from 'react';
import type { BackupDestination, BackupVersion, WindowShell } from '../../bridge';
import { Button, Sheet } from '../../parts';
import { Row } from './Group';
import { versionText } from './scheduleText';
import { sizeText } from '../../shared';

type Read = { state: 'loading' } | { state: 'error'; message: string } | { state: 'done'; versions: BackupVersion[] };

export function HistorySheet({ for: target, shell, onClose }: { for: BackupDestination | null; shell: WindowShell; onClose(): void }) {
  // 关上的那一下里面还是它（Sheet 收上去时不变成空的）；每打开一回是新的一回、重新读（同一个地方关了马上再开也重读，防：读不到时关了重开还是那句错）
  const [last, setLast] = useState(target);
  const [round, setRound] = useState(0);
  const [wasOpen, setWasOpen] = useState(target !== null);
  if (target && target !== last) setLast(target);
  if ((target !== null) !== wasOpen) {
    setWasOpen(target !== null);
    if (target) setRound(round + 1);
  }
  const shown = target ?? last;
  return shown ? <SheetBody key={round} open={target !== null} destination={shown} shell={shell} onClose={onClose} /> : null;
}

/** 「3,456 个文件 · 1.3 GB」；读不出来的不写 */
export function versionDesc(version: BackupVersion): string {
  const parts = [version.files === null ? null : `${version.files.toLocaleString('en-US')} 个文件`, version.bytes === null ? null : sizeText(version.bytes)];
  return parts.filter(Boolean).join(' · ');
}

function SheetBody({ open, destination, shell, onClose }: { open: boolean; destination: BackupDestination; shell: WindowShell; onClose(): void }) {
  const [read, setRead] = useState<Read>({ state: 'loading' });
  const load = useCallback(async () => {
    setRead({ state: 'loading' });
    const result = await shell.backup.history(destination.id);
    if (!result.ok) return setRead({ state: 'error', message: result.reason === 'offline' ? '无法连接后台，未能读取' : result.message });
    setRead({ state: 'done', versions: result.value });
  }, [shell, destination.id]);
  useEffect(() => {
    void load();
  }, [load]);
  const now = new Date();
  return (
    <Sheet
      open={open}
      onClose={onClose}
      title={`${destination.name} 的历史版本`}
      foot={
        <>
          <span className="sheet-gap" />
          {read.state === 'error' && <Button onClick={() => void load()}>重试</Button>}
          <Button variant={read.state === 'error' ? 'secondary' : 'primary'} onClick={onClose}>
            关闭
          </Button>
        </>
      }
    >
      <p className="set-sheet-lead">
        {read.state === 'done' && read.versions.length ? `共 ${read.versions.length} 个版本。` : ''}
        每个版本仅保存与上一版本不同的部分，几乎不占用额外空间。
      </p>
      {read.state === 'loading' && (
        <p className="set-form-status" role="status">
          {destination.kind === 'folder' ? '正在读取' : `正在连接「${destination.name}」并读取`}
        </p>
      )}
      {read.state === 'error' && (
        <p className="set-form-status" role="status" data-tone="error">
          {`读取失败：${read.message}`}
        </p>
      )}
      {read.state === 'done' &&
        (read.versions.length ? (
          <div className="set-card" data-surface="group" data-versions="">
            {read.versions.map((version, index) => (
              <Row key={version.id} label={versionText(version.time, now)} desc={versionDesc(version) || undefined} data-row={version.id}>
                {index === 0 && <span className="set-val">最新版本</span>}
              </Row>
            ))}
          </div>
        ) : (
          <p className="set-form-status" role="status">
            尚无备份。点「立即备份」开始第一次备份
          </p>
        ))}
    </Sheet>
  );
}
