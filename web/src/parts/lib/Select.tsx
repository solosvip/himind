// 下拉选择（DESIGN.md「输入框三种」）：胶囊、右边上下箭头，点开是菜单、现在选的那一项打勾。
// 纸上、白块上是浅灰底；灰色分组块里是白底带轻影（照外面那层的 data-surface="group" 自己认，select.css）。键盘：空格、回车、↓↑ 都能打开，打开时停在现在选的那一项上。
// 眼下用不上（disabled）时字变灰、点不开。选项多了能分几段：写一项 { heading } 是一段的小标题，前面空一条线（功能分配里网上模型和本机 AI 工具）。
import type { KeyboardEvent } from 'react';
import { Icon } from '../../icons';
import { cx } from './cx';
import { openMenu } from './float/floatStore';
import type { MenuEntry } from './float/menuModel';
import './focus.css';
import './select.css';

/** note：菜单里这一项右边的短话（「找不到了」），收着的框里只写 label */
export type SelectOption<V extends string> = { value: V; label: string; note?: string };
/** 一段的小标题（不能选） */
export type SelectHeading = { heading: string };

const isOption = <V extends string>(entry: SelectOption<V> | SelectHeading): entry is SelectOption<V> => 'value' in entry;

export function Select<V extends string>({
  value,
  options,
  onChange,
  label,
  disabled = false,
  className,
  placeholder,
  prefix,
}: {
  value: V;
  options: readonly (SelectOption<V> | SelectHeading)[];
  onChange: (value: V) => void;
  /** 选的是什么（读屏软件念「名字：现在选的」） */
  label: string;
  disabled?: boolean;
  className?: string;
  /** 还没选时框里写的灰字（「选择服务商」）：现在的值不在选项里时写它 */
  placeholder?: string;
  /** 收着的框里写在前面的灰字，光看选的那个字不知道选的是什么时用（「思考深度 低」） */
  prefix?: string;
}) {
  const current = options.filter(isOption).find((option) => option.value === value);
  const entries = options.flatMap((entry): MenuEntry[] =>
    isOption(entry)
      ? [{ label: entry.label, value: entry.note, checked: entry.value === value, radio: true, onSelect: () => entry.value !== value && onChange(entry.value) }]
      : [{ kind: 'separator' }, { kind: 'heading', label: entry.heading }],
  );
  const open = (button: HTMLElement) =>
    openMenu(button, entries, { initial: Math.max(0, entries.findIndex((entry) => 'checked' in entry && entry.checked)) });
  const key = (event: KeyboardEvent<HTMLButtonElement>) => {
    if (event.key !== 'ArrowDown' && event.key !== 'ArrowUp') return;
    event.preventDefault();
    open(event.currentTarget);
  };
  return (
    <button
      type="button"
      className={cx('select part-focus', className)}
      disabled={disabled}
      aria-haspopup="menu"
      aria-label={`${label}：${current?.label ?? placeholder ?? ''}`}
      onClick={(event) => open(event.currentTarget)}
      onKeyDown={key}
    >
      {prefix && <span className="select-prefix">{prefix}</span>}
      <span className="select-value" data-empty={current ? undefined : ''}>
        {current?.label ?? placeholder}
      </span>
      <Icon name="updown" size="sm" />
    </button>
  );
}
