// 设置页的一组、一行（DESIGN.md「八、零件」设置，照新原型 设置.js 的 group、row）：
// 一组＝组标题（15 半粗），下面是浅灰分组块；整组的说明收在标题后面的 ⓘ 里，悬停才看；组下面的小字只留真要提醒的话（warn）。
// 一行 48 高，带一行说明的 68；名字加粗，下面一行灰字说它现在怎样或有什么用，右边放这一行的按钮、开关、数字。
import type { ReactNode } from 'react';
import { RowButton } from '../../parts';

export function Group({ title, note, warn, off = false, children, ...rest }: {
  title: string;
  note?: string;
  warn?: string;
  /** 眼下用不上（本地处理没有要处理的内容时的时间设置）：整组变淡、点不了，标题和说明照常能读 */
  off?: boolean;
  children: ReactNode;
  'data-group'?: string;
}) {
  return (
    <section className="set-group" aria-label={title} data-off={off || undefined} {...rest}>
      <div className="set-group-h">
        <div className="set-group-t">{title}</div>
        {note && <RowButton className="set-info" icon="info" size="sm" label={note} />}
      </div>
      <div className="set-card" data-surface="group" inert={off}>
        {children}
      </div>
      {warn && <p className="set-foot">{warn}</p>}
    </section>
  );
}

export function Row({ lead, label, desc, children, className, ...rest }: {
  /** 名字左边的状态标记（StatusMark） */
  lead?: ReactNode;
  label: ReactNode;
  /** 行里的第二行小字 */
  desc?: ReactNode;
  children?: ReactNode;
  className?: string;
  'data-row'?: string;
}) {
  return (
    <div className={className ? `set-row ${className}` : 'set-row'} data-two={desc ? '' : undefined} {...rest}>
      {lead}
      <div className="set-text">
        <div className="set-label">{label}</div>
        {desc && <div className="set-desc">{desc}</div>}
      </div>
      {children && <div className="set-end">{children}</div>}
    </div>
  );
}
