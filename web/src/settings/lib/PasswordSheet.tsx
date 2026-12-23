// 设备份密码的窗口（第 1 段第 27 张工单，施工地图「这一版先支持哪些备份目的地」）：输两遍、勾「我已经把密码抄下来了」才能设，
// 明确提醒密码丢了就打不开备份。框下面一直写着还差什么（两遍不一样、太短、还没勾），不用点了才知道为什么点不了。
// 密码只往后台送（后台存进钥匙串），窗口关上就清空。在框里按 ↩ 等于点「设好」。
// change：改备份密码（第 30 张）——多一个「旧密码」框，新密码同样输两遍、勾抄下来；后台说旧密码不对时红字说。
import { useEffect, useState, type KeyboardEvent } from 'react';
import { MAX_PASSWORD, MIN_PASSWORD, type Backup, type WindowShell } from '../../bridge';
import { Button, CheckRow, isComposing, Sheet, TextInput } from '../../parts';

export function PasswordSheet({ open, shell, change = false, onClose, onSaved }: {
  open: boolean;
  shell: WindowShell;
  change?: boolean;
  onClose(): void;
  onSaved(backup: Backup): void;
}) {
  // 每打开一回是一个新的窗口（上回输的、勾的都不留）；关的时候还是它，收上去的动画放得完
  const [round, setRound] = useState(0);
  const [was, setWas] = useState(open);
  if (open !== was) {
    setWas(open);
    if (open) setRound(round + 1);
  }
  return <SheetBody key={round} open={open} shell={shell} change={change} onClose={onClose} onSaved={onSaved} />;
}

/** 还差什么才能设；都齐了是 null */
export function missing(first: string, second: string, copied: boolean): string | null {
  if ([...first].length < MIN_PASSWORD) return `密码至少需要 ${MIN_PASSWORD} 个字符`;
  if ([...first].length > MAX_PASSWORD) return `密码不能超过 ${MAX_PASSWORD} 个字符`;
  if (second !== first) return second ? '两次输入的密码不一致' : '请再次输入密码以确认';
  if (!copied) return '记下密码后，请勾选上方的确认项';
  return null;
}

/** 改密码时还差什么：先输旧密码，新密码和设的时候一样，还不能和旧的一样 */
export function changeMissing(old: string, first: string, second: string, copied: boolean): string | null {
  if (!old) return '请先输入当前的备份密码';
  if (first && first === old) return '新密码不能与旧密码相同';
  return missing(first, second, copied)?.replace(/^密码/, '新密码') ?? null;
}

function SheetBody({ open, shell, change, onClose, onSaved }: { open: boolean; shell: WindowShell; change: boolean; onClose(): void; onSaved(backup: Backup): void }) {
  const [old, setOld] = useState('');
  const [first, setFirst] = useState('');
  const [second, setSecond] = useState('');
  const [copied, setCopied] = useState(false);
  const [saving, setSaving] = useState(false);
  const [refused, setRefused] = useState<string | null>(null);
  const lack = change ? changeMissing(old, first, second, copied) : missing(first, second, copied);
  // 关上就把输的密码清掉，不留在网页里
  useEffect(() => {
    if (open) return;
    setOld('');
    setFirst('');
    setSecond('');
  }, [open]);

  const save = async () => {
    if (lack || saving) return;
    setSaving(true);
    const result = change ? await shell.backup.changePassword(old, first) : await shell.backup.setPassword(first);
    setSaving(false);
    if (!result.ok) return setRefused(result.reason === 'offline' ? `无法连接后台，${change ? '未能更改' : '未能设置'}` : `${change ? '更改失败' : '设置失败'}：${result.message}`);
    onSaved(result.value);
  };
  const enter = (event: KeyboardEvent) => {
    if (event.key !== 'Enter' || isComposing(event.nativeEvent)) return;
    event.preventDefault();
    void save();
  };
  const field = (label: string, value: string, edit: (value: string) => void, placeholder: string, autoComplete = 'new-password') => (
    <label className="set-form-row">
      <span>{label}</span>
      <TextInput
        type="password"
        value={value}
        placeholder={placeholder}
        autoComplete={autoComplete}
        spellCheck={false}
        onChange={(event) => {
          edit(event.currentTarget.value);
          setRefused(null);
        }}
        onKeyDown={enter}
      />
    </label>
  );
  // 还差什么用灰字提示；只有第二遍输够了长度还不一样、后台不收时才是红字
  const mismatch = lack === '两次输入的密码不一致' && [...second].length >= [...first].length;
  return (
    <Sheet
      open={open}
      onClose={onClose}
      title={change ? '更改备份密码' : '设置备份密码'}
      foot={
        <>
          <span className="sheet-gap" />
          <Button onClick={onClose}>取消</Button>
          <Button variant="primary" busy={saving} disabled={lack !== null} onClick={() => void save()}>
            {change ? '更改密码' : '设置密码'}
          </Button>
        </>
      }
    >
      <p className="set-sheet-lead">
        {change
          ? '更改后，以前的备份也使用新密码打开。未连接的备份位置将在连接后自动更换。'
          : '备份使用此密码加密，所有备份位置共用。在新 Mac 上还原时需要输入一次。'}
      </p>
      <div className="set-form">
        {change && field('旧密码', old, setOld, '当前的备份密码', 'current-password')}
        {field(change ? '新密码' : '密码', first, setFirst, `至少 ${MIN_PASSWORD} 个字符`)}
        {field('确认密码', second, setSecond, '再次输入密码')}
      </div>
      <p className="set-pw-warn" role="note">
        如果忘记密码，任何人都无法打开备份，包括你自己。
      </p>
      <CheckRow className="set-check" checked={copied} onChange={setCopied}>
        {change ? '我已记下新密码' : '我已记下密码'}
      </CheckRow>
      <p className="set-form-status" role="status" data-tone={refused || mismatch ? 'error' : undefined}>
        {refused ?? lack ?? ''}
      </p>
    </Sheet>
  );
}
