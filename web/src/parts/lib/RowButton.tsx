// 行里的小按钮（DESIGN.md「零件」⑤）：只有图标，平时是图标灰，悬停出浅灰圆、图标变深；说明写在 label 里。
// 按它的时候整行不算按下（press.ts 跳过行里的按钮）。在做（busy）时图标换成呼吸的小点，点了不算。
import type { ButtonHTMLAttributes } from 'react';
import { Icon, type IconName, type IconSize } from '../../icons';
import { busyProps } from './busy';
import { cx } from './cx';
import { StatusDot } from './StatusDot';
import { tipProps } from './tip';
import './focus.css';
import './rowButton.css';

export type RowButtonProps = Omit<ButtonHTMLAttributes<HTMLButtonElement>, 'type' | 'children'> & {
  icon: IconName;
  label: string;
  shortcut?: string;
  /** sm：标签胶囊那么高（24），给挤的地方 */
  size?: 'md' | 'sm';
  /** 图标多大：平时是小号；放在工具栏那一条里的（侧栏顶上的「隐藏侧栏」）用工具栏的大号 */
  iconSize?: IconSize;
  pressed?: boolean;
  tone?: 'accent' | 'star';
  busy?: boolean;
};

export function RowButton({ icon, label, shortcut, size = 'md', iconSize = 'sm', pressed, tone = 'accent', busy = false, className, onClick, ...rest }: RowButtonProps) {
  return (
    <button
      {...rest}
      type="button"
      className={cx('row-button part-focus', className)}
      data-size={size}
      data-tone={tone}
      aria-pressed={pressed}
      aria-label={label}
      {...tipProps(label, shortcut)}
      {...busyProps(busy, onClick, rest['aria-disabled'])}
    >
      {busy ? <StatusDot state="running" /> : <Icon name={icon} size={iconSize} />}
    </button>
  );
}
