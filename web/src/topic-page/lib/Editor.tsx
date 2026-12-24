// 能写几行的编辑框：高度跟着字长；⌘回车存，Esc 取消。
import { useLayoutEffect, useRef, useState, type KeyboardEvent } from 'react';
import { Button, isComposing, TextArea } from '../../parts';
import './topicEdit.css';

interface EditorProps {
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

export function Editor({ value, label, note, onSave, onCancel }: EditorProps) {
  const [text, setText] = useState(value);
  const box = useRef<HTMLDivElement>(null);
  const area = () => box.current!.querySelector('textarea')!;
  useLayoutEffect(() => fitHeight(area()), [text]);
  useLayoutEffect(() => {
    const field = area();
    field.focus({ preventScroll: true });
    field.setSelectionRange(field.value.length, field.value.length);
    // 连底下「取消」「保存」那一排一起露出来
    box.current!.scrollIntoView({ block: 'nearest' });
  }, []);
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
      <TextArea aria-label={label} rows={1} value={text} onChange={(event) => setText(event.target.value)} onKeyDown={key} />
      <div className="tp-editor-foot">
        {note && <small>{note}</small>}
        <Button size="sm" onClick={onCancel}>
          取消
        </Button>
        <Button size="sm" variant="primary" onClick={save}>
          保存
        </Button>
      </div>
    </div>
  );
}
