// 侧栏的一行（DESIGN.md「零件」行、「三、颜色」选中和悬停）：30 高，左边 20 宽的一列放图标、文字从同一条线开始、右边淡字数字。
// 悬停、选中、按下都是同一种灰块，按下的那一刻就是选中的样子（和访达侧栏一样）；quiet：下面那一栏里已经有一行选着，这一行退成浅一档。
// tone="accent"：侧栏导航（知识库、各来源）的图标是强调色，选中也不变，窗口在后台时变灰；分类、作者、废纸篓的图标照旧是灰的。
// 是一颗按钮：键盘能挪到、空格和回车能按；现在在看的那一行写 aria-current。
// 有子分类的分类（快速决策和技能第 16 张）写 expanded：名字后面多一个小箭头，读屏软件也念得出开没开。
// 作者那几行（第 14 张工单）左边一列放的是头像（lead），不是图标；「全部作者」右边是一个 ›（trailing，放在数字的位置）。
import type { ButtonHTMLAttributes, ReactNode } from 'react';
import { Icon, type IconName } from '../../icons';
import { cx } from './cx';
import { pressOnDown } from './press';
import './focus.css';
import './navRow.css';

export type NavRowProps = Omit<ButtonHTMLAttributes<HTMLButtonElement>, 'type' | 'children'> & {
  label: string;
  /** 右边的淡字数字；0 和不写都不显示 */
  count?: number;
  /** 右边放在数字位置上的图标（有它就不写数字） */
  trailing?: IconName;
  /** 下面还有一层：名字后面跟一个淡淡的小箭头，收着朝右、展开着朝下；点的是整行，不是箭头 */
  expanded?: boolean;
  selected?: boolean | 'quiet';
  tone?: 'plain' | 'accent';
} & ({ icon: IconName; lead?: never } | { lead: ReactNode; icon?: never });

export function NavRow({ icon, lead, label, count, trailing, expanded, selected = false, tone = 'plain', className, onPointerDown, ...rest }: NavRowProps) {
  return (
    <button
      {...rest}
      type="button"
      className={cx('nav-row part-focus', className)}
      data-tone={tone}
      data-selected={selected === false ? undefined : selected === 'quiet' ? 'quiet' : ''}
      aria-current={selected === false ? undefined : 'page'}
      aria-expanded={expanded}
      onPointerDown={(event) => {
        onPointerDown?.(event);
        pressOnDown(event);
      }}
    >
      <span className="nav-row-lead">{icon ? <Icon name={icon} size="md" /> : lead}</span>
      <span className="nav-row-label">{label}</span>
      {expanded !== undefined && (
        <span className="nav-row-fold">
          <Icon name="chevronR" size="sm" />
        </span>
      )}
      {trailing ? (
        <span className="nav-row-trail">
          <Icon name={trailing} size="md" />
        </span>
      ) : count ? (
        <span className="nav-row-count">{count}</span>
      ) : null}
    </button>
  );
}
