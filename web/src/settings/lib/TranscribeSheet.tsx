// 填网上语音识别服务的窗口（视频转文字第 01 张，照 ModelSheet）：接口地址、模型名、密钥三行；左下角「测试」照框里现在填的试
// （还没存也能试），不通的那一项标红（后台看得出是哪一项时：地址、模型名、密钥），原因写在框下面；右下角「取消」「保存」。
// 密钥框留空就是不改（钥匙串里那把照旧），网页这边从不知道原来那把是什么。在框里按 ↩ 等于点「保存」；存不上不关窗口，原话写在框下面。
import { useState } from 'react';
import type { TranscribeEngine, TranscribeSettings, TranscribeTested, WindowShell } from '../../bridge';
import { Button, Sheet } from '../../parts';
import { enterTo, FormField, FormStatusLine, saveRefused, testRefused, useSheetFor, type FormStatus } from './sheetForm';

/** 开着窗口时的样子：存了以后「用什么转」是 engine；now 是后台现在存着的 */
export interface TranscribeSheetFor {
  engine: TranscribeEngine | null;
  now: TranscribeSettings;
}

interface Form {
  url: string;
  model: string;
  key: string;
}

export function TranscribeSheet({ for: target, shell, onClose, onSaved }: {
  for: TranscribeSheetFor | null;
  shell: WindowShell;
  onClose(): void;
  onSaved(saved: TranscribeSettings): void;
}) {
  const { shown, key } = useSheetFor(target);
  return shown ? <SheetBody key={key} open={target !== null} target={shown} shell={shell} onClose={onClose} onSaved={onSaved} /> : null;
}

function SheetBody({ open, target, shell, onClose, onSaved }: {
  open: boolean;
  target: TranscribeSheetFor;
  shell: WindowShell;
  onClose(): void;
  onSaved(saved: TranscribeSettings): void;
}) {
  const [form, setForm] = useState<Form>({ url: target.now.url, model: target.now.model, key: '' });
  const [status, setStatus] = useState<FormStatus<TranscribeTested>>({ kind: 'none' });
  const [saving, setSaving] = useState(false);
  const ready = form.url.trim() !== '' && form.model.trim() !== '';
  const edit = (field: keyof Form, value: string) => {
    setForm((before) => ({ ...before, [field]: value }));
    // 改了填的，刚才测的结果和标红的那一项就不算了
    setStatus({ kind: 'none' });
  };
  const key = form.key.trim() ? form.key : undefined;

  const test = async () => {
    setStatus({ kind: 'testing' });
    const result = await shell.transcribe.test({ url: form.url, model: form.model, key });
    setStatus(result.ok ? { kind: 'tested', tested: result.value } : testRefused(result));
  };
  const save = async () => {
    if (!ready || saving) return;
    setSaving(true);
    const result = await shell.transcribe.save({ engine: target.engine, url: form.url, model: form.model, key });
    setSaving(false);
    if (!result.ok) return setStatus(saveRefused(result));
    onSaved(result.value);
  };
  const enter = enterTo(() => void save());
  const wrong = status.kind === 'tested' && !status.tested.ok ? status.tested.field : null;
  const field = (label: string, name: keyof Form, placeholder: string, password = false) => (
    <FormField
      label={label}
      name={name}
      value={form[name]}
      placeholder={placeholder}
      password={password}
      invalid={wrong === name}
      onChange={(value) => edit(name, value)}
      onEnter={enter}
    />
  );
  return (
    <Sheet
      open={open}
      onClose={onClose}
      title="在线语音识别服务"
      foot={
        <>
          <Button busy={status.kind === 'testing'} disabled={!ready} onClick={() => void test()} data-act="test">
            测试
          </Button>
          <span className="sheet-gap" />
          <Button onClick={onClose}>取消</Button>
          <Button variant="primary" busy={saving} disabled={!ready} onClick={() => void save()}>
            保存
          </Button>
        </>
      }
    >
      <p className="set-sheet-lead">
        支持 OpenAI 兼容的语音识别接口。视频的音频将发送给该服务。
      </p>
      <div className="set-form">
        {field('接口地址', 'url', 'https://api.example.com/v1')}
        {field('模型名', 'model', '例如 whisper-1')}
        {field('密钥', 'key', target.now.hasKey ? '已储存在钥匙串中，留空则不更改' : '储存在本机钥匙串中', true)}
      </div>
      <FormStatusLine status={status} />
    </Sheet>
  );
}
