// 添加、编辑一个 GitHub 标签的窗口（GitHub这条线第 15 张）：名称，和写给 AI 的说明（什么样的项目用它）。改了名称，用着它的项目一起换。
// 没存上（重名、太长、后台没开）不关窗口，原因写在下面。
import { useState } from 'react';
import { MAX_TAG_NAME, MAX_TAG_NOTE, type ProjectTag } from '../../bridge';
import { Button, Sheet, TextArea } from '../../parts';
import { alsoChanged, type Send } from './projectTags';
import { enterTo, FormField, FormStatusLine, saveRefused, useSheetFor, type FormStatus } from './sheetForm';
import './aiModels.css';
import './knowledge.css';

interface Target {
  /** null 是添加 */
  tag: ProjectTag | null;
}

export function TagSheet({ for: target, send, onClose }: { for: Target | null; send: Send; onClose(): void }) {
  const { shown, key } = useSheetFor(target);
  return shown ? <Body key={key} open={target !== null} tag={shown.tag} send={send} onClose={onClose} /> : null;
}

function Body({ open, tag, send, onClose }: Target & { open: boolean; send: Send; onClose(): void }) {
  const [name, setName] = useState(tag?.name ?? '');
  const [note, setNote] = useState(tag?.note ?? '');
  const [status, setStatus] = useState<FormStatus>({ kind: 'none' });
  const [busy, setBusy] = useState(false);
  const clean = name.trim(), said = note.trim();
  const tooLong = clean.length > MAX_TAG_NAME ? `名称最多 ${MAX_TAG_NAME} 个字` : null;

  const save = async () => {
    if (!clean || tooLong || busy) return;
    const renamed = tag !== null && clean !== tag.name, noted = said !== (tag?.note ?? '');
    if (tag && !renamed && !noted) return onClose();
    setBusy(true);
    const failed = tag
      ? await send({ action: 'edit', name: tag.name, ...(renamed ? { to: clean } : {}), ...(noted ? { note: said } : {}) }, {
        label: `编辑标签「${tag.name}」`,
        toast: renamed ? ({ projects }) => `已改名为「${clean}」${alsoChanged(projects, '随之更改')}` : undefined,
      })
      : await send({ action: 'add', name: clean, ...(said ? { note: said } : {}) }, { label: `添加标签「${clean}」` });
    setBusy(false);
    if (failed) setStatus(saveRefused(failed));
    else onClose();
  };
  const edit = (change: () => void) => {
    change();
    setStatus({ kind: 'none' });
  };
  return (
    <Sheet
      open={open}
      onClose={onClose}
      title={tag ? `编辑标签「${tag.name}」` : '添加标签'}
      foot={
        <>
          <span className="sheet-gap" />
          <Button onClick={onClose}>取消</Button>
          <Button variant="primary" busy={busy} disabled={!clean || tooLong !== null} onClick={() => void save()}>
            {tag ? '保存' : '添加'}
          </Button>
        </>
      }
    >
      <div className="set-form">
        <FormField label="名称" name="name" value={name} placeholder="例如 知识库问答" invalid={tooLong !== null} onChange={(value) => edit(() => setName(value))}
          onEnter={enterTo(() => void save())} />
        <label className="set-form-row" data-tall="" data-field="note">
          <span>说明</span>
          <TextArea rows={3} maxLength={MAX_TAG_NOTE} value={note} placeholder="供 AI 参照：什么样的项目使用此标签，可留空" spellCheck={false}
            onChange={(event) => {
              const value = event.currentTarget.value;
              edit(() => setNote(value));
            }} />
        </label>
      </div>
      <FormStatusLine status={tooLong ? { kind: 'refused', message: tooLong } : status} />
    </Sheet>
  );
}
