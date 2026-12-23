// 给分类起名、改名（新原型 范围栏.js 的 catEdit）：那一行原地变成白底输入框，字和别的行对齐；一出来就选中原来的名字。
// ↩ 存（空着的不存），Esc 不改了；点到别处也算不改（侧栏里点别的、拖别的东西时不留着一个半截的输入框）。
import { useEffect, useRef, type KeyboardEvent } from 'react';
import { MAX_NAME } from '../../bridge';
import { cleanName } from '../../categories';
import { isComposing } from '../../parts';

/** 点到别处以后等这么久再收：点的就是旁边的「＋」时，让它先收到这一下 */
const BLUR_MS = 120;

export interface NameEditProps {
  value: string;
  /** 写的是子分类的名字：往里缩一格 */
  sub?: boolean;
  onDone(name: string): void;
  onCancel(): void;
}

export function NameEdit({ value, sub = false, onDone, onCancel }: NameEditProps) {
  const input = useRef<HTMLInputElement>(null);
  const done = useRef(false);
  useEffect(() => {
    input.current?.focus();
    input.current?.select();
  }, []);
  const key = (event: KeyboardEvent<HTMLInputElement>) => {
    if (event.key === 'Enter') {
      const name = cleanName(event.currentTarget.value);
      if (!name || isComposing(event.nativeEvent)) return;
      done.current = true;
      onDone(name);
    } else if (event.key === 'Escape') {
      // 拼音打到一半按 Esc 是取消拼音，不是不改了
      if (isComposing(event.nativeEvent)) return;
      done.current = true;
      onCancel();
    } else return;
    event.preventDefault();
    event.stopPropagation();
  };
  return (
    <input
      ref={input}
      className="sb-edit"
      data-sub={sub ? '' : undefined}
      defaultValue={value}
      placeholder="分类名称，回车保存"
      aria-label={value ? `重命名「${value}」` : '新分类的名称'}
      maxLength={MAX_NAME}
      onKeyDown={key}
      onBlur={() => setTimeout(() => done.current || onCancel(), BLUR_MS)}
    />
  );
}
