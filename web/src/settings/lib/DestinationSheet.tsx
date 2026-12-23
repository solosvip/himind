// 添加服务器或 NAS（SFTP）、对象存储的窗口（第 1 段第 28 张工单，施工地图「这一版先支持哪些备份目的地」）：每种只摆它要的几项。
// 框下面一直写着还差哪一项（灰字，按钮点不了也知道为什么）；左下角「测试连接」照框里现在填的连一次，不通时红字说是哪一项、那一项的框标红、光标挪过去。
// 「添加」先连一次（和测试连接一样），通了再叫后台在那里建备份、记下；不通就停在这个窗口里改。改了哪一项，上回连的结果就不算了。
// 服务器密码、对象存储的钥匙只往后台送（后台存进钥匙串），窗口关上就清空。在框里按 ↩ 等于点「添加」。
import { useEffect, useRef, useState, type KeyboardEvent } from 'react';
import type { Backup, BackupTested, RemoteFields, WindowShell } from '../../bridge';
import { Button, isComposing, Sheet } from '../../parts';
import { RemoteFieldsForm } from './RemoteFieldsForm';
import { blank, missing, type RemoteKind } from './remoteForm';

type Status =
  | { kind: 'none' }
  | { kind: 'testing' }
  | { kind: 'tested'; tested: BackupTested }
  | { kind: 'adding' }
  | { kind: 'refused'; message: string };

export function DestinationSheet({ kind, shell, onClose, onAdded }: { kind: RemoteKind | null; shell: WindowShell; onClose(): void; onAdded(backup: Backup): void }) {
  // 每打开一回是一张新表；关的那一下里面还是它（收上去的动画放得完）
  const [round, setRound] = useState(0);
  const [last, setLast] = useState(kind);
  if (kind && kind !== last) setLast(kind);
  const [was, setWas] = useState(kind);
  if (kind !== was) {
    setWas(kind);
    if (kind) setRound(round + 1);
  }
  const shown = kind ?? last;
  return shown ? <SheetBody key={`${shown}-${round}`} open={kind !== null} kind={shown} shell={shell} onClose={onClose} onAdded={onAdded} /> : null;
}

function SheetBody({ open, kind, shell, onClose, onAdded }: { open: boolean; kind: RemoteKind; shell: WindowShell; onClose(): void; onAdded(backup: Backup): void }) {
  const [fields, setFields] = useState<RemoteFields>(() => blank(kind));
  const [status, setStatus] = useState<Status>({ kind: 'none' });
  const form = useRef<HTMLDivElement>(null);
  const lack = missing(fields);
  const busy = status.kind === 'testing' || status.kind === 'adding';
  const wrong = status.kind === 'tested' && !status.tested.ok ? status.tested.field : null;
  // 关上就把填的密码、钥匙清掉，不留在网页里
  useEffect(() => {
    if (!open) setFields(blank(kind));
  }, [open, kind]);
  // 连不上、说是哪一项错了：光标挪到那一项
  useEffect(() => {
    if (wrong) form.current?.querySelector<HTMLElement>(`[data-field="${wrong}"] :is(input, button)`)?.focus();
  }, [wrong]);

  const change = (next: RemoteFields) => {
    setFields(next);
    if (!busy) setStatus({ kind: 'none' });
  };
  const connect = async (): Promise<BackupTested | null> => {
    setStatus({ kind: 'testing' });
    const result = await shell.backup.test(fields);
    if (!result.ok) {
      setStatus({ kind: 'refused', message: result.reason === 'offline' ? '无法连接后台，未能测试连接' : `连接失败：${result.message}` });
      return null;
    }
    setStatus({ kind: 'tested', tested: result.value });
    return result.value;
  };
  const add = async () => {
    if (lack || busy) return;
    const tested = await connect();
    if (!tested?.ok) return;
    setStatus({ kind: 'adding' });
    const result = await shell.backup.addRemote(fields);
    if (!result.ok) return setStatus({ kind: 'refused', message: result.reason === 'offline' ? '无法连接后台，未能添加' : `添加失败：${result.message}` });
    onAdded(result.value);
  };
  const enter = (event: KeyboardEvent) => {
    if (event.key !== 'Enter' || isComposing(event.nativeEvent)) return;
    event.preventDefault();
    void add();
  };
  return (
    <Sheet
      open={open}
      onClose={onClose}
      title={kind === 'sftp' ? '添加服务器或 NAS' : '添加对象存储'}
      foot={
        <>
          <Button busy={status.kind === 'testing'} disabled={lack !== null || busy} onClick={() => void connect()} data-act="test">
            测试连接
          </Button>
          <span className="sheet-gap" />
          <Button onClick={onClose}>取消</Button>
          <Button variant="primary" busy={status.kind === 'adding'} disabled={lack !== null || busy} onClick={() => void add()} data-act="add">
            添加
          </Button>
        </>
      }
    >
      <p className="set-sheet-lead">
        {kind === 'sftp'
          ? '通过 SFTP 连接服务器或 NAS（群晖、威联通均自带）。备份加密后上传。'
          : '请先在服务商处创建存储桶和一对仅供 himind 使用的访问密钥。备份加密后上传。'}
      </p>
      <div className="set-form" ref={form}>
        <RemoteFieldsForm fields={fields} wrong={wrong} withName onChange={change} onEnter={enter} />
      </div>
      <p className="set-form-status" role="status" data-tone={toneOf(status)}>
        {textOf(status, lack?.message ?? null)}
      </p>
    </Sheet>
  );
}

const toneOf = (status: Status) =>
  status.kind === 'tested' ? (status.tested.ok ? 'success' : 'error') : status.kind === 'refused' ? 'error' : undefined;

function textOf(status: Status, lack: string | null): string {
  if (status.kind === 'testing') return '正在连接';
  if (status.kind === 'adding') return '已连接，正在创建备份';
  if (status.kind === 'tested') return status.tested.message;
  if (status.kind === 'refused') return status.message;
  return lack ?? '';
}
