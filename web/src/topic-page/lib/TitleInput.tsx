// 改名：题目原地变成一个框，回车或点别处存，Esc 取消。
import { useLayoutEffect, useRef, type KeyboardEvent } from 'react';
import { isComposing } from '../../parts';
import { fitHeight } from './Editor';

export function TitleInput({ value, onSave, onCancel }: { value: string; onSave(text: string): void; onCancel(): void }) {
  const field = useRef<HTMLTextAreaElement>(null);
  const done = useRef(false);
  const end = (text: string | null) => {
    if (done.current) return;
    done.current = true;
    const name = text?.replace(/\s+/g, ' ').trim();
    if (name && name !== value) onSave(name);
    else onCancel();
  };
  const fit = () => fitHeight(field.current!);
  useLayoutEffect(() => {
    fit();
    field.current!.select();
  }, []);
  const key = (event: KeyboardEvent<HTMLTextAreaElement>) => {
    if (isComposing(event.nativeEvent)) return;
    if (event.key === 'Enter') {
      event.preventDefault();
      end(event.currentTarget.value);
    } else if (event.key === 'Escape') {
      event.stopPropagation();
      end(null);
    }
  };
  return (
    <h1>
      <textarea
        ref={field}
        className="tp-title-input"
        aria-label="主题名称"
        rows={1}
        defaultValue={value}
        onInput={fit}
        onKeyDown={key}
        onBlur={(event) => end(event.currentTarget.value)}
      />
    </h1>
  );
}
