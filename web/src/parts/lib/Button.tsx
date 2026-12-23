// 主要、次要按钮，危险按钮，和写成一段字的按钮（DESIGN.md「零件」⑥⑦）。
// 在做（busy）时图标换成呼吸的小点，点了不算；不用 disabled，焦点留在按钮上（用键盘按的人不会被甩回页面开头）。
import type { ButtonHTMLAttributes, ReactNode, Ref } from 'react';
import { Icon, type IconName } from '../../icons';
import { busyProps } from './busy';
import { cx } from './cx';
import { StatusDot } from './StatusDot';
import './button.css';
import './focus.css';

export type ButtonProps = Omit<ButtonHTMLAttributes<HTMLButtonElement>, 'type'> & {
  /** secondary 浅灰底黑字（默认）；primary 强调色底白字；danger 淡红底红字；plain 强调色字、不垫底 */
  variant?: 'secondary' | 'primary' | 'danger' | 'plain';
  /** sm：行里、卡片里的小按钮 */
  size?: 'md' | 'sm';
  icon?: IconName;
  busy?: boolean;
  type?: 'button' | 'submit';
  /** 要把焦点挪过来的（第一次打开那一屏：选到网盘里的，焦点挪到「更换位置」上） */
  ref?: Ref<HTMLButtonElement>;
  children: ReactNode;
};

export function Button({ variant = 'secondary', size = 'md', icon, busy = false, type = 'button', className, onClick, children, ...rest }: ButtonProps) {
  return (
    <button
      {...rest}
      type={type}
      className={cx('button part-focus', className)}
      data-variant={variant}
      data-size={size}
      {...busyProps(busy, onClick, rest['aria-disabled'])}
    >
      {busy ? <StatusDot state="running" /> : icon && <Icon name={icon} size={size === 'sm' ? 'sm' : 'md'} />}
      {children}
    </button>
  );
}
