// 输入框四种（DESIGN.md「零件」）：搜索框（左边放大镜、有字时右边一个清除）、表单框、能写几行的表单框、没有框的大字输入行。
// 搜索框和表单框一样高 30；放在玻璃上用白底（surface="glass"），放在白块、纸上用浅灰底；聚焦时一律白底加一条细边，不要彩色光圈。
// 搜索框里按 Esc：有字先清空（和 Mac 的搜索框一样），没字才交给外面。
import { useRef, type InputHTMLAttributes, type KeyboardEvent, type Ref, type TextareaHTMLAttributes } from 'react';
import { Icon } from '../../icons';
import { cx } from './cx';
import { tipProps } from './tip';
import './field.css';
import './focus.css';
import { isComposing } from './composing';

type InputProps = Omit<InputHTMLAttributes<HTMLInputElement>, 'value' | 'onChange' | 'type'>;

export function SearchField({
  value,
  onChange,
  label,
  surface = 'block',
  shortcut,
  className,
  onKeyDown,
  ...rest
}: InputProps & {
  value: string;
  onChange: (value: string) => void;
  /** 搜什么（读屏软件念；占位字不算标签） */
  label: string;
  surface?: 'block' | 'glass';
  /** 没聚焦时右边淡淡写一个快捷键（⌘F） */
  shortcut?: string;
}) {
  const input = useRef<HTMLInputElement>(null);
  const clear = () => {
    onChange('');
    input.current?.focus();
  };
  const key = (event: KeyboardEvent<HTMLInputElement>) => {
    onKeyDown?.(event);
    // 拼音打到一半按 Esc 是取消拼音，不清空
    if (event.defaultPrevented || event.key !== 'Escape' || !value || isComposing(event.nativeEvent)) return;
    event.preventDefault();
    event.stopPropagation();
    onChange('');
  };
  return (
    <div className={cx('search-field', className)} data-surface={surface}>
      <Icon name="search" size="md" />
      <input
        {...rest}
        ref={input}
        type="search"
        aria-label={label}
        value={value}
        onChange={(event) => onChange(event.target.value)}
        onKeyDown={key}
      />
      {value ? (
        <button type="button" className="search-field-clear part-focus" aria-label="清除" {...tipProps('清除')} onClick={clear}>
          <Icon name="xCircle" size="md" />
        </button>
      ) : (
        shortcut && (
          <kbd className="search-field-key" aria-hidden="true">
            {shortcut}
          </kbd>
        )
      )}
    </div>
  );
}

/** 表单框：写得不对时给 invalid（一圈红细边，读屏软件也知道），说明写在框下面、由用的地方摆 */
export function TextInput({ invalid, className, ...rest }: InputHTMLAttributes<HTMLInputElement> & { invalid?: boolean }) {
  return <input type="text" {...rest} className={cx('text-input', className)} aria-invalid={invalid || undefined} />;
}

/** 能写几行的表单框：高照 rows，写多了在里面滚；回车是换行 */
export function TextArea({ className, ...rest }: TextareaHTMLAttributes<HTMLTextAreaElement>) {
  return <textarea {...rest} className={cx('text-input text-area', className)} />;
}

/** 大字输入行：搜索面板、⌘K 顶上那一行，没有框 */
export function BigInput({ className, ref, ...rest }: InputHTMLAttributes<HTMLInputElement> & { ref?: Ref<HTMLInputElement> }) {
  return <input type="text" {...rest} ref={ref} className={cx('big-input', className)} />;
}
