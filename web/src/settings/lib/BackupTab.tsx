// 设置的「备份」页（第 1 段第 27 张工单，照新原型 设置.js 的 backup；施工地图「这一版先支持哪些备份目的地」）。
// 先设备份密码（输两遍、勾「我已经抄下来了」，PasswordSheet），再添加备份到哪（「添加」弹一个菜单选哪种：外接硬盘或文件夹由外框弹系统的面板选，
// 服务器或 NAS、对象存储在 DestinationSheet 里填，第 28 张），点「立即备份」。
// 还没设密码时密码那一组排在最上面、备份到哪那一组变淡：该做哪一步一眼看得出。设好以后备份到哪排上面，密码那组只说设好了。
// 最上面一行说整体（正在备份到哪；没在备份说上次怎样），每个目的地一行说它自己正传到几成、上次的结果、现在连没连着。
// 正在备份时每秒问一次进度，做完弹一句结果；平时隔几秒问一次（硬盘插拔了这里自己变）。
// 第 29 张：「备份方式」那一组管什么时候自动备份（ScheduleGroup）；每个地方的「管理」里、「留多少历史版本」那一行都能看历史版本（HistorySheet）。
// 第 30 张：每个地方的「管理」里、「恢复演练」那一行都能现在就演练，做完弹一句结果（这一回里有备份的，说备份的结果）。
// 第 30 张：设好密码以后「备份密码」那一行能「更改」（PasswordSheet 的 change），换完弹一句哪些换好了、哪些连上以后自动换。
// 第 30 张：「从备份还原」那一组（RestoreGroup）平时排最下面；资料库是空的、还没设密码（像是刚换了新 Mac）时排最上面；
// 正在还原时也排最上面，别的几组变淡、点不了（还原期间不备份）。
import { useEffect, useRef, useState } from 'react';
import { DRILL_FILES, type Backup, type BackupDestination, type BackupRunning, type WindowShell } from '../../bridge';
import { askConfirm, Button, showToast, StatusMark, openMenu } from '../../parts';
import { destinationLine, destinationMark, drillDoneText, finishedText, passwordDoneText, passwordLine, summary } from './backupState';
import { DestinationSheet } from './DestinationSheet';
import { Group, Row } from './Group';
import { HistorySheet } from './HistorySheet';
import { PasswordSheet } from './PasswordSheet';
import type { RemoteKind } from './remoteForm';
import { RestoreGroup, useRestore } from './RestoreGroup';
import { MacsRow } from './MacsRow';
import { isRestoring } from './restoreState';
import { DrillRow, HistoryRow, ScheduleGroup } from './ScheduleGroup';
import { TidyRows } from './TidyRows';
import { isPast, useRemote, valueOf } from './useRemote';

/** 正在备份时、平时各隔多久问一次 */
const POLL_RUNNING = 1000;
const POLL_IDLE = 5000;

/** 正忙时「立即备份」那颗按钮写什么；别的几步都是正在备份 */
const RUNNING: Partial<Record<BackupRunning['phase'], string>> = { drill: '正在演练', password: '正在更改密码', restore: '正在恢复', erase: '正在删除' };

export function BackupTab({ shell, online }: { shell: WindowShell; online: boolean | null }) {
  const [busy, setBusy] = useState(false);
  const { remote, set } = useRemote('备份', () => shell.backup.state(), { online, every: busy ? POLL_RUNNING : POLL_IDLE });
  const backup = valueOf(remote);
  const [sheet, setSheet] = useState<'set' | 'change' | null>(null);
  const [adding, setAdding] = useState(false);
  const [remoteSheet, setRemoteSheet] = useState<RemoteKind | null>(null);
  const [starting, setStarting] = useState(false);
  const [historyOf, setHistoryOf] = useState<BackupDestination | null>(null);
  const { restore, set: setRestore } = useRestore(shell, online);
  const restoring = !!restore && isRestoring(restore);
  const was = useRef<Backup | undefined>(undefined);
  /** 这一回在忙的时候做过哪几步（有备份的说备份的结果；只换密码的说换密码的；只演练的说演练的） */
  const phases = useRef(new Set<string>());
  useEffect(() => {
    setBusy(!!backup?.running);
    if (isPast(remote)) return;
    if (backup?.running) phases.current.add(backup.running.phase);
    // 刚做完一次备份、一回演练、换完密码：说结果
    const ended = was.current?.running;
    if (ended && backup && !backup.running) {
      const seen = phases.current;
      const backedUp = ['snapshot', 'upload', 'prune'].some((phase) => seen.has(phase));
      const result = backedUp
        ? finishedText(backup)
        : seen.has('password')
          ? passwordDoneText(backup)
          : seen.has('drill') ? drillDoneText(backup.destinations.find((one) => one.id === ended.destination)) : null;
      if (result) showToast(result.text, { icon: result.ok ? 'check' : 'alert' });
      phases.current = new Set();
    }
    was.current = backup;
  }, [backup, remote]);

  const off = online === false || !backup || restoring;
  const failed = (message: string, offline: boolean) => showToast(offline ? '无法连接后台，操作未完成' : message, { icon: 'alert' });
  const added = (next: Backup) => {
    set(next);
    showToast(`已添加「${next.destinations.at(-1)?.name ?? '备份'}」，点「立即备份」开始第一次备份`, { icon: 'check' });
  };
  const addFolder = async () => {
    const picked = await shell.backup.pickFolder();
    if (!picked.ok) return failed(`选择失败：${picked.message}`, picked.reason === 'offline');
    if (picked.value === null) return;
    setAdding(true);
    const result = await shell.backup.addFolder(picked.value, '');
    setAdding(false);
    if (!result.ok) return failed(`添加失败：${result.message}`, result.reason === 'offline');
    added(result.value);
  };
  const add = (at: HTMLElement) =>
    openMenu(at, [
      { label: '外接硬盘或文件夹', icon: 'folder', onSelect: () => void addFolder() },
      { label: '服务器或 NAS（SFTP）', icon: 'globe', onSelect: () => setRemoteSheet('sftp') },
      { label: '对象存储（阿里云 OSS、腾讯云 COS 等）', icon: 'cloud', onSelect: () => setRemoteSheet('s3') },
    ]);
  const run = async () => {
    setStarting(true);
    const result = await shell.backup.run();
    setStarting(false);
    if (!result.ok) return failed(`无法开始备份：${result.message}`, result.reason === 'offline');
    set(result.value);
  };
  const drill = async (destination: BackupDestination) => {
    const result = await shell.backup.drill(destination.id);
    if (!result.ok) return failed(`无法开始恢复演练：${result.message}`, result.reason === 'offline');
    set(result.value);
  };
  const remove = async (destination: BackupDestination) => {
    const yes = await askConfirm({
      title: `停止备份到「${destination.name}」？`,
      detail:
        destination.kind === 'folder'
          ? '已有的备份将保留，以后可重新添加此文件夹继续使用。'
          : '已有的备份将保留，钥匙串中的账号将被删除；以后可重新添加继续使用。',
      confirmLabel: '移除',
    });
    if (!yes) return;
    const result = await shell.backup.remove(destination.id);
    if (!result.ok) return failed(`移除失败：${result.message}`, result.reason === 'offline');
    set(result.value);
    showToast(`已移除「${destination.name}」`);
  };
  const more = (destination: BackupDestination, at: HTMLElement) =>
    openMenu(
      at,
      [
        { label: '历史版本', icon: 'clock', onSelect: () => setHistoryOf(destination) },
        { label: '恢复演练', icon: 'check', disabled: !destination.lastOkAt || !destination.reachable || !!running, onSelect: () => void drill(destination) },
        { kind: 'separator' },
        { label: '移除', danger: true, onSelect: () => void remove(destination) },
      ],
      { align: 'end' },
    );

  const top = backup ? summary(backup, new Date()) : null;
  const running = backup?.running ?? null;
  const status = (
    <Group key="状态" title="备份状态" note={`恢复演练：抽查备份数据，随机还原 ${DRILL_FILES} 个文件与本机比对。`} off={!backup?.password || restoring} data-group="备份状态">
      <Row
        label={top?.label ?? (remote.state === 'error' ? `无法读取：${remote.message}` : '正在读取')}
        desc={top && <span data-tone={top.desc.tone}>{top.desc.text}</span>}
        data-row="立即备份"
      >
        <Button size="sm" busy={!!running || starting} disabled={off || !backup.destinations.length} onClick={() => void run()}>
          {running ? RUNNING[running.phase] ?? '正在备份' : '立即备份'}
        </Button>
      </Row>
      <DrillRow backup={backup} onDrill={(one) => void drill(one)} />
      <TidyRows shell={shell} backup={backup ?? null} off={off} onBackup={set} />
      <MacsRow shell={shell} backup={backup ?? null} off={off} onBackup={set} />
    </Group>
  );
  const destinations = (
    <Group
      key="到哪"
      title="备份位置"
      note="内容加密后存入备份位置，首次之后仅备份新增和更改的内容。模型、运行环境和缓存不备份，还原后可重新下载。"
      off={!backup?.password || restoring}
      data-group="备份到哪"
    >
      {backup?.destinations.map((destination) => {
        const line = destinationLine(destination, backup, new Date());
        const mark = destinationMark(destination, backup, line);
        return (
          <div key={destination.id} className="set-row" data-two="" data-destination={destination.id} data-kind={destination.kind}>
            <StatusMark state={mark.state} value={mark.value} label={`备份到「${destination.name}」的进度`} />
            <div className="set-text">
              <div className="set-label">{destination.name}</div>
              <div className="set-desc" data-tone={line.flag ? undefined : line.tone}>
                {line.flag && <span className="set-flag">{line.flag}</span>}
                {line.flag && ' · '}
                {line.text}
              </div>
            </div>
            <div className="set-end">
              <Button
                size="sm"
                disabled={off}
                aria-haspopup="menu"
                aria-label={`管理「${destination.name}」`}
                onClick={(event) => more(destination, event.currentTarget)}
              >
                管理
              </Button>
            </div>
          </div>
        );
      })}
      <button type="button" className="set-add part-focus" disabled={off || adding} aria-haspopup="menu" onClick={(event) => add(event.currentTarget)}>
        {adding ? '正在创建备份' : '添加备份位置'}
      </button>
    </Group>
  );
  const password = (
    <Group
      key="密码"
      title="安全"
      note="所有备份位置共用一个密码，储存在本机钥匙串中，平时无需输入；在新 Mac 上还原时需要输入一次。"
      off={restoring}
      data-group="备份密码"
    >
      <Row label="备份密码" desc={backup ? passwordLine(backup) : '正在读取'} data-row="备份密码">
        {backup && !backup.password && (
          <Button size="sm" variant="primary" disabled={off} onClick={() => setSheet('set')}>
            设置密码
          </Button>
        )}
        {backup?.password && (
          <Button
            size="sm"
            busy={running?.phase === 'password'}
            disabled={off || (!!running && running.phase !== 'password')}
            onClick={() => setSheet('change')}
          >
            更改
          </Button>
        )}
      </Row>
    </Group>
  );
  const schedule = (
    <ScheduleGroup key="方式" {...{ backup, shell, online }} off={off || !backup.password} onSaved={set} />
  );
  const restoreGroup = (
    <RestoreGroup key="还原" restore={restore} shell={shell} off={online === false} onChange={setRestore}>
      {!!backup?.destinations.length && !restoring && <HistoryRow backup={backup} onHistory={setHistoryOf} />}
    </RestoreGroup>
  );
  const fresh = !!backup && !backup.password;
  const newMac = fresh && restore?.phase === 'idle' && !restore.blocked;
  const groups = restoring
    ? [restoreGroup, status, destinations, schedule, password]
    : newMac
      ? [restoreGroup, password, status, destinations, schedule]
      : fresh
        ? [password, status, destinations, schedule, restoreGroup]
        : [status, destinations, schedule, restoreGroup, password];
  return (
    <>
      {groups}
      <PasswordSheet
        open={sheet !== null}
        change={sheet === 'change'}
        shell={shell}
        onClose={() => setSheet(null)}
        onSaved={(next) => {
          const changed = sheet === 'change';
          setSheet(null);
          set(next);
          // 改密码：换完再说结果（上面的 useEffect）
          if (!changed) showToast('已设置备份密码，接下来可添加备份位置', { icon: 'check' });
        }}
      />
      <HistorySheet for={historyOf} shell={shell} onClose={() => setHistoryOf(null)} />
      <DestinationSheet
        kind={remoteSheet}
        shell={shell}
        onClose={() => setRemoteSheet(null)}
        onAdded={(next) => {
          setRemoteSheet(null);
          added(next);
        }}
      />
    </>
  );
}
