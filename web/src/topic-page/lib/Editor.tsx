// 能写几行的编辑框：高度跟着字长；⌘回车存，Esc 取消。打了一半的字记在 editing.ts 那一份上，框收走再画出来还在。
import { useLayoutEffect, useRef, useState, type KeyboardEvent } from 'react';
import { Button, isComposing, TextArea } from '../../parts';
import { firstSeen, keepTyped, type Editing } from './editing';
import './topicEdit.css';

export interface EditorProps {
  /** 开着的是哪一处 */
  at: Editing;
  /** 原来的字 */
  value: string;
  label: string;
  /** 框下面一句：〔1〕是什么之类 */
  note?: string;
  onSave(text: string): void;
  onCancel(): void;
}

/** 框跟着字长，不在里面滚 */
export function fitHeight(field: HTMLTextAreaElement) {
  field.style.height = 'auto';
  field.style.height = `${field.scrollHeight}px`;
}

/** 框底下那一排：一句说明，「取消」「保存」 */
export function EditorFoot({ note, onSave, onCancel }: { note?: string; onSave(): void; onCancel(): void }) {
  return (
    <div className="tp-editor-foot">
      {note && <small>{note}</small>}
      <Button size="sm" onClick={onCancel}>
        取消
      </Button>
      <Button size="sm" variant="primary" onClick={onSave}>
        保存
      </Button>
    </div>
  );
}

export function Editor({ at, value, label, note, onSave, onCancel }: EditorProps) {
  const [text, setText] = useState(at.draft ?? value);
  const box = useRef<HTMLDivElement>(null);
  const area = () => box.current!.querySelector('textarea')!;
  useLayoutEffect(() => fitHeight(area()), [text]);
  useLayoutEffect(() => {
    if (!firstSeen(at)) return;
    const field = area();
    field.focus({ preventScroll: true });
    field.setSelectionRange(field.value.length, field.value.length);
    // 连底下「取消」「保存」那一排一起露出来
    box.current!.scrollIntoView({ block: 'nearest' });
  }, [at]);
  const type = (typed: string) => {
    setText(typed);
    keepTyped(at, typed);
  };
  const save = () => (text.trim() ? onSave(text.trim()) : onCancel());
  const key = (event: KeyboardEvent) => {
    if (isComposing(event.nativeEvent)) return;
    if (event.key === 'Escape') {
      event.stopPropagation();
      onCancel();
    } else if (event.key === 'Enter' && event.metaKey) {
      event.preventDefault();
      save();
    }
  };
  return (
    <div className="tp-editor" ref={box}>
      <TextArea aria-label={label} rows={1} value={text} onChange={(event) => type(event.target.value)} onKeyDown={key} />
      <EditorFoot {...{ note, onCancel }} onSave={save} />
    </div>
  );
}
