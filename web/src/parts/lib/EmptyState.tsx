// 空状态（DESIGN.md「零件」）：一个灰图标、一句说明、下一步怎么做；整页出错也用它。放在列表那一栏的正中。
import type { ReactNode } from 'react';
import type { IconName } from '../../icons';
import { IconBadge } from './IconBadge';
import './emptyState.css';

export function EmptyState({ icon, title, note, children }: { icon: IconName; title: string; note?: string; children?: ReactNode }) {
  return (
    <div className="empty-state">
      <IconBadge icon={icon} />
      <p className="empty-state-title">{title}</p>
      {note && <p className="empty-state-note">{note}</p>}
      {children && <div className="empty-state-acts">{children}</div>}
    </div>
  );
}
