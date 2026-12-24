// 改名：题目原地变成一个框，回车或点别处存，Esc 取消。
import { useLayoutEffect, useRef, type KeyboardEvent } from 'react';
import { isComposing } from '../../parts';
import { fitHeight } from './Editor';
import './topicEdit.css';

interface TitleInputProps {
  value: string;
  /** 上次没存成时打的字 */
  draft?: string;
  /** 改的是什么（读屏念的） */
  label?: string;
  onSave(text: string): void;
  onCancel(): void;
}

export function TitleInput({ value, draft, label = '主题名称', onSave, onCancel }: TitleInputProps) {
  const field = useRef<HTMLTextAreaElement>(null);
  const done = useRef(false);
  // 打开框那一刻的名字：有没有改过照它算。后台这时改了名，没动字就回车不把新名字盖回去
  const base = useRef(value);
  const end = (text: string | null) => {
    if (done.current) return;
    done.current = true;
    const name = text?.replace(/\s+/g, ' ').trim();
    if (name && name !== base.current) onSave(name);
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
        aria-label={label}
        rows={1}
        defaultValue={draft ?? value}
        onInput={fit}
        onKeyDown={key}
        onBlur={(event) => end(event.currentTarget.value)}
      />
    </h1>
  );
}
