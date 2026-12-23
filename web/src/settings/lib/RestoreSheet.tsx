// 从备份还原的窗口（第 1 段第 30 张工单）：选备份在哪（外接硬盘或文件夹由外框弹系统的面板选；服务器、对象存储填的和添加时一样，RemoteFieldsForm），输备份密码，
// 「找备份」先叫后台打开那份备份看最近一份是什么时候的，找到了按钮变成「开始还原」。没找到红字说为什么、那一项标红、光标挪过去；改了哪一项，上回找的结果就不算了。
// 框下面一直写着还差哪一项（灰字，按钮点不了也知道为什么）。备份密码、服务器密码、钥匙只往后台送，窗口关上就清空。在框里按 ↩ 等于点那个蓝按钮。
import { useEffect, useRef, useState, type KeyboardEvent } from 'react';
import type { RemoteFields, Restore, RestoreChecked, RestoreFrom, WindowShell } from '../../bridge';
import { Button, isComposing, Segmented, Sheet, TextInput } from '../../parts';
import { versionDesc } from './HistorySheet';
import { MacPick } from './MacPick';
import { RemoteFieldsForm } from './RemoteFieldsForm';
import { blank, missing } from './remoteForm';
import { versionText } from './scheduleText';

type Where = RestoreFrom['kind'];

type Status =
  | { kind: 'none' }
  | { kind: 'checking' }
  | { kind: 'checked'; checked: RestoreChecked }
  | { kind: 'starting' }
  | { kind: 'refused'; message: string };

const WHERE: readonly { value: Where; label: string }[] = [
  { value: 'folder', label: '外接硬盘或文件夹' },
  { value: 'sftp', label: '服务器或 NAS' },
  { value: 's3', label: '对象存储' },
];

export function RestoreSheet({ open, shell, onClose, onStarted }: { open: boolean; shell: WindowShell; onClose(): void; onStarted(restore: Restore): void }) {
  // 每打开一回是一张新表
  const [round, setRound] = useState(0);
  const [was, setWas] = useState(open);
  if (open !== was) {
    setWas(open);
    if (open) setRound(round + 1);
  }
  return <SheetBody key={round} open={open} shell={shell} onClose={onClose} onStarted={onStarted} />;
}

function SheetBody({ open, shell, onClose, onStarted }: { open: boolean; shell: WindowShell; onClose(): void; onStarted(restore: Restore): void }) {
  const [where, setWhere] = useState<Where>('folder');
  const [path, setPath] = useState<string | null>(null);
  const [remote, setRemote] = useState<RemoteFields>(() => blank('sftp'));
  const [password, setPassword] = useState('');
  const [status, setStatus] = useState<Status>({ kind: 'none' });
  /** 那里有几个资料库的备份时挑了哪个（MacPick）；查找完默认最近备份的那个 */
  const [library, setLibrary] = useState<string | null>(null);
  const form = useRef<HTMLDivElement>(null);
  const from: RestoreFrom | null = where === 'folder' ? (path ? { kind: 'folder', path } : null) : remote;
  const lack = lackOf(where, path, remote, password);
  const busy = status.kind === 'checking' || status.kind === 'starting';
  const found = status.kind === 'checked' && status.checked.ok ? status.checked : null;
  const wrong = status.kind === 'checked' && !status.checked.ok ? status.checked.field : null;
  // 关上就把填的密码、钥匙清掉
  useEffect(() => {
    if (open) return;
    setPassword('');
    setRemote(blank('sftp'));
  }, [open]);
  // 没找到、说是哪一项：光标挪到那一项
  useEffect(() => {
    if (wrong) form.current?.querySelector<HTMLElement>(`[data-field="${wrong}"] :is(input, button)`)?.focus();
  }, [wrong]);

  const changed = () => {
    if (!busy) setStatus({ kind: 'none' });
  };
  const choose = (next: Where) => {
    setWhere(next);
    if (next !== 'folder' && next !== remote.kind) setRemote(blank(next));
    changed();
  };
  const pick = async () => {
    const picked = await shell.backup.pickFolder();
    if (!picked.ok) return setStatus({ kind: 'refused', message: picked.reason === 'offline' ? '无法连接后台，未能选择' : `选择失败：${picked.message}` });
    if (picked.value === null) return;
    setPath(picked.value);
    changed();
  };
  const check = async () => {
    if (lack || busy || !from) return;
    setStatus({ kind: 'checking' });
    const result = await shell.backup.restore.check(from, password);
    if (!result.ok) return setStatus({ kind: 'refused', message: result.reason === 'offline' ? '无法连接后台，未能查找' : `查找失败：${result.message}` });
    setLibrary(result.value.macs?.[0]?.library ?? null);
    setStatus({ kind: 'checked', checked: result.value });
  };
  const start = async () => {
    if (!found || busy || !from) return;
    setStatus({ kind: 'starting' });
    const result = await shell.backup.restore.start(from, password, found.macs ? (library ?? undefined) : undefined);
    if (!result.ok) return setStatus({ kind: 'refused', message: result.reason === 'offline' ? '无法连接后台，未能开始' : `无法开始还原：${result.message}` });
    onStarted(result.value);
  };
  const go = () => void (found ? start() : check());
  const enter = (event: KeyboardEvent) => {
    if (event.key !== 'Enter' || isComposing(event.nativeEvent)) return;
    event.preventDefault();
    go();
  };

  const host = where === 'sftp' && remote.kind === 'sftp' ? remote.host.trim() : '';
  return (
    <Sheet
      open={open}
      onClose={onClose}
      title="从备份还原"
      foot={
        <>
          <span className="sheet-gap" />
          <Button onClick={onClose}>取消</Button>
          <Button variant="primary" busy={busy} disabled={lack !== null || busy} onClick={go} data-act={found ? 'start' : 'check'}>
            {found ? '开始还原' : '查找备份'}
          </Button>
        </>
      }
    >
      <p className="set-sheet-lead">
        先还原列表和设置，再从新到旧下载收藏中的文件，下载期间可正常使用。
      </p>
      <div className="set-form" ref={form}>
        <div className="set-form-row" data-field="kind">
          <span>备份位置</span>
          <Segmented surface="block" label="备份位置" value={where} options={WHERE} onChange={choose} />
        </div>
        {where === 'folder' ? (
          <div className="set-form-row" data-field="path" data-invalid={wrong === 'path' || undefined}>
            <span>文件夹</span>
            <Button title={path ?? undefined} onClick={() => void pick()}>
              {path ? `「${path.split('/').filter(Boolean).at(-1) ?? path}」` : '选择外接硬盘或文件夹'}
            </Button>
          </div>
        ) : (
          <RemoteFieldsForm
            fields={remote}
            wrong={wrong}
            withName={false}
            onChange={(next) => {
              setRemote(next);
              changed();
            }}
            onEnter={enter}
          />
        )}
        <label className="set-form-row" data-field="backup_password" data-invalid={wrong === 'backup_password' || undefined}>
          <span>备份密码</span>
          <TextInput
            type="password"
            value={password}
            placeholder="创建此备份时设置的密码"
            autoComplete="off"
            spellCheck={false}
            invalid={wrong === 'backup_password'}
            onChange={(event) => {
              setPassword(event.currentTarget.value);
              changed();
            }}
            onKeyDown={enter}
          />
        </label>
        {found?.macs && <MacPick macs={found.macs} value={library} onChange={setLibrary} />}
      </div>
      <p className="set-form-status" role="status" data-tone={toneOf(status)}>
        {textOf(status, lack, host)}
      </p>
    </Sheet>
  );
}

function lackOf(where: Where, path: string | null, remote: RemoteFields, password: string): string | null {
  if (where === 'folder' && !path) return '请先选择备份位置：外接硬盘，或其中的「himind备份」文件夹';
  if (where !== 'folder') {
    const lack = missing(remote);
    if (lack) return lack.message;
  }
  return password ? null : '请输入创建此备份时设置的密码';
}

const toneOf = (status: Status) =>
  status.kind === 'checked' ? (status.checked.ok ? 'success' : 'error') : status.kind === 'refused' ? 'error' : undefined;

function textOf(status: Status, lack: string | null, host: string): string {
  if (status.kind === 'checking') return host ? `正在连接「${host}」并查找` : '正在查找';
  if (status.kind === 'starting') return '正在开始还原';
  if (status.kind === 'refused') return status.message;
  if (status.kind === 'checked') {
    const { checked } = status;
    if (!checked.ok || !checked.time) return checked.message ?? '未找到备份';
    if (checked.macs) return `已找到 ${checked.macs.length} 台 Mac 的备份`;
    const desc = versionDesc({ id: '', time: checked.time, files: checked.files, bytes: checked.bytes });
    return `已找到：${versionText(checked.time, new Date())} 的备份${desc ? `，${desc}` : ''}`;
  }
  return lack ?? '';
}
