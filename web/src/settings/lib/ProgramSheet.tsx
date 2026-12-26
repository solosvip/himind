// 设置「给其他 AI 用」里「本地模型」里「添加程序」的窗口（本地模型共享第 03 张）：先起名字（↩ 等于点「添加」）；
// 添好了同一个窗口换成那个程序的接入信息（AccessSheet：接口地址、密钥、模型名，逐项复制或全部复制），点「完成」关上。
// 密钥网页不存（关上就不记得了）；存不上（后台不认、没开）不关窗口，原话写在框下面。
import { useState } from 'react';
import type { Sharing, WindowShell } from '../../bridge';
import { Button, Sheet } from '../../parts';
import { AccessSheet, type Access } from './AccessSheet';
import { enterTo, FormField, FormStatusLine, saveRefused, useSheetFor, type FormStatus } from './sheetForm';

export function ProgramSheet({ open, shell, onClose, onAdded, onCopy }: {
  open: boolean;
  shell: WindowShell;
  onClose(): void;
  /** 添好了：后台回的样子（列表里多了它） */
  onAdded(sharing: Sharing): void;
  /** 复制一样：text 是什么、what 是提示条上说复制了什么 */
  onCopy(text: string, what: string): void;
}) {
  const { shown, key } = useSheetFor(open ? true : null);
  return shown ? <SheetBody key={key} open={open} shell={shell} onClose={onClose} onAdded={onAdded} onCopy={onCopy} /> : null;
}

function SheetBody({ open, shell, onClose, onAdded, onCopy }: {
  open: boolean;
  shell: WindowShell;
  onClose(): void;
  onAdded(sharing: Sharing): void;
  onCopy(text: string, what: string): void;
}) {
  const [name, setName] = useState('');
  const [status, setStatus] = useState<FormStatus>({ kind: 'none' });
  const [saving, setSaving] = useState(false);
  const [done, setDone] = useState<Access | null>(null);
  const ready = name.trim() !== '';

  const add = async () => {
    if (!ready || saving) return;
    setSaving(true);
    const result = await shell.settings.changeSharing({ add: name.trim() });
    setSaving(false);
    if (!result.ok) return setStatus(saveRefused(result));
    if (!result.value.added) return setStatus({ kind: 'refused', message: '添加失败：后台没有返回密钥' });
    onAdded(result.value);
    setDone({ sharing: result.value, key: result.value.added.key, name: name.trim() });
  };

  if (done) {
    return <AccessSheet open={open} title={`已添加「${done.name}」`} access={done} onClose={onClose} onCopy={onCopy} />;
  }

  return (
    <Sheet
      open={open}
      onClose={onClose}
      title="添加程序"
      foot={
        <>
          <Button onClick={onClose}>取消</Button>
          <Button variant="primary" busy={saving} disabled={!ready} onClick={() => void add()}>
            添加
          </Button>
        </>
      }
    >
      <p className="set-sheet-lead">为要使用本地模型的程序起个名字，himind 会为它生成专用的密钥。</p>
      <div className="set-form">
        <FormField
          label="名称"
          name="name"
          value={name}
          placeholder="例如 记忆系统"
          onChange={(value) => {
            setName(value);
            setStatus({ kind: 'none' });
          }}
          onEnter={enterTo(() => void add())}
        />
      </div>
      <FormStatusLine status={status} />
    </Sheet>
  );
}
