// 整行是一个勾（DESIGN.md「零件」勾选框；第 1 段第 49 张工单）：左边一个勾选框，后面写这一行是什么，点这一行哪里都能勾上、去掉。
// 它就是一颗按钮（读屏念「勾选框」、勾没勾），空格、回车能勾；禁用时点不动、变淡。用它的五处：设置里各来源的图片、视频下不下、
// 设备份密码时「我已经抄下来了」、进知识库判断那一步的相关条目、整理备份的全选、设计规范页。
// 两种：row（默认）是弹出窗口、表单里的一行，带圆角，悬停浅灰；
// inline 是一行里并排的几个勾（设置里一个来源的「图片」「视频」），只占勾和字那么宽，点这一块哪里都算。
// 和上下隔多远、要不要往两边伸出去，由放它的地方加 className 定。
import type { ButtonHTMLAttributes, ReactNode } from 'react';
import { CheckBox } from './CheckBox';
import { cx } from './cx';
import './focus.css';
import './checkRow.css';

export type CheckRowProps = Omit<ButtonHTMLAttributes<HTMLButtonElement>, 'type' | 'role' | 'onClick' | 'onChange' | 'aria-checked' | 'children'> & {
  /** 'mixed'：勾着一部分（全选那个勾），点了是全勾上 */
  checked: boolean | 'mixed';
  /** 点了：交出点完以后勾没勾 */
  onChange(next: boolean): void;
  kind?: 'row' | 'inline';
  children: ReactNode;
};

export function CheckRow({ checked, onChange, kind = 'row', className, children, ...rest }: CheckRowProps) {
  return (
    <button
      {...rest}
      type="button"
      className={cx('check-row part-focus', className)}
      role="checkbox"
      aria-checked={checked}
      data-kind={kind}
      onClick={() => onChange(checked !== true)}
    >
      <CheckBox checked={checked} />
      {children}
    </button>
  );
}
