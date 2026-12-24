// 详情里一个分区的标题条（推文的评论区、GitHub 项目的说明书）：小标题、一句小字、右边的按钮；往下滚时停在工具栏下面，和工具栏算一条。
// 里面放什么由用的人给：<h2> 是小标题，小字写成 .section-bar-note，靠右的自己写 margin-left: auto。
import type { ReactNode } from 'react';
import { cx } from './cx';
import { useStuck } from './useStuck';
import './sectionBar.css';

export function SectionBar({ className, children }: { className?: string; children: ReactNode }) {
  const { mark, stuck } = useStuck();
  return (
    <>
      <div ref={mark} aria-hidden />
      <div className={cx('section-bar', className)} data-stuck={stuck ? '' : undefined}>
        {children}
      </div>
    </>
  );
}
