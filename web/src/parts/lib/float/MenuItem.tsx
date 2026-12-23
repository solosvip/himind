// 菜单里的一项：打勾那一列（这一组有打勾的才留）、图标、名字（下面可以带一句说明）、同一行右边的短字（有下一级的写现在选的是什么，装在小胶囊里）、快捷键、往下一级的小箭头。
// 高亮由菜单管（aria-activedescendant 指着它），这一项自己不拿焦点。
import type { PointerEvent } from 'react';
import { Icon } from '../../../icons';
import type { MenuItemEntry } from './menuModel';

export function MenuItem({
  id,
  index,
  entry,
  checks,
  highlighted,
  open,
  onPointerMove,
  onPointerLeave,
  onClick,
}: {
  id: string;
  index: number;
  entry: MenuItemEntry;
  checks: boolean;
  highlighted: boolean;
  open: boolean;
  onPointerMove: (event: PointerEvent<HTMLButtonElement>) => void;
  onPointerLeave: (event: PointerEvent<HTMLButtonElement>) => void;
  onClick: () => void;
}) {
  const checkable = entry.checked !== undefined;
  return (
    <button
      type="button"
      id={id}
      data-index={index}
      tabIndex={-1}
      disabled={entry.disabled}
      role={checkable ? (entry.radio ? 'menuitemradio' : 'menuitemcheckbox') : 'menuitem'}
      aria-checked={checkable ? entry.checked : undefined}
      aria-haspopup={entry.submenu ? 'menu' : undefined}
      aria-expanded={entry.submenu ? open : undefined}
      className="menu-item"
      data-highlighted={highlighted || undefined}
      data-open={open || undefined}
      data-danger={entry.danger || undefined}
      data-has-detail={entry.detail !== undefined || undefined}
      onPointerMove={onPointerMove}
      onPointerLeave={onPointerLeave}
      onClick={(event) => {
        event.stopPropagation();
        onClick();
      }}
    >
      {checks && <span className="menu-check">{entry.checked && <Icon name="check" size="md" />}</span>}
      {entry.icon && <Icon name={entry.icon} size="md" className="menu-icon" />}
      <span className="menu-label">
        <span className="menu-name">{entry.label}</span>
        {entry.detail !== undefined && <span className="menu-detail">{entry.detail}</span>}
      </span>
      {entry.value !== undefined && (
        <span className="menu-value" data-pill={entry.submenu ? '' : undefined}>
          {entry.value}
        </span>
      )}
      {entry.shortcut && <kbd className="menu-key">{entry.shortcut}</kbd>}
      {entry.submenu && <Icon name="chevronR" size="sm" className="menu-sub-icon" />}
    </button>
  );
}
