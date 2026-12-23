// 列表的一行（DESIGN.md「三、颜色」「五、间距与对齐」）：悬停、选中、按下都是同一种灰色圆角块，左右各缩进 row-inset；
// 每行之间一条细线，只从内容线画到内容线；悬停、选中、按下的那一行上下两条线藏掉。
// 只管样子和按下的反馈；选哪一行、键盘上下挪由用它的列表管（role、aria-selected 也由列表给）。
import type { HTMLAttributes, ReactNode, Ref } from 'react';
import { cx } from './cx';
import { pressOnDown } from './press';
import './listRow.css';

export function RowList({ className, children, ref, ...rest }: HTMLAttributes<HTMLOListElement> & { children: ReactNode; ref?: Ref<HTMLOListElement> }) {
  return (
    <ol {...rest} ref={ref} className={cx('row-list', className)}>
      {children}
    </ol>
  );
}

export function ListRow({
  selected = false,
  flush = false,
  className,
  onPointerDown,
  children,
  ...rest
}: HTMLAttributes<HTMLLIElement> & {
  /** true：选中（焦点在这一栏）；'quiet'：选中，但焦点在别的栏，灰块淡一档 */
  selected?: boolean | 'quiet';
  /** 通栏直角：灰底和细线铺到这一栏两边（伸出去多少列表写在 --flush 上） */
  flush?: boolean;
  children: ReactNode;
}) {
  return (
    <li
      {...rest}
      className={cx('list-row', className)}
      data-flush={flush ? '' : undefined}
      data-selected={selected === false ? undefined : selected === 'quiet' ? 'quiet' : ''}
      onPointerDown={(event) => {
        onPointerDown?.(event);
        pressOnDown(event);
      }}
    >
      {children}
    </li>
  );
}
