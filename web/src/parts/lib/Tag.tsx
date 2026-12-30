// 胶囊两种（DESIGN.md「零件」）：标签胶囊（分类、搜索条件，浅灰底高 24，左边可带图标、右边可带 ×）和数字胶囊。
// 标签胶囊三种用法：只是写着（不给 onClick）；整颗能点（给 onClick）；名字能点、右边 × 去掉（给 onRemove，名字能点再给 onClick）。
// 左边放图标（icon）或者一个小头像（lead，搜索条件里的作者）。keepFocus：点了焦点留在原处（底下的框里点 ×、「＋作者」，接着打字）。
import type { MouseEvent, ReactNode } from 'react';
import { Icon, type IconName } from '../../icons';
import { cx } from './cx';
import { tipProps } from './tip';
import './focus.css';
import './tag.css';

type TagProps = {
  icon?: IconName;
  /** 图标的位置上放一个小头像（xs） */
  lead?: ReactNode;
  keepFocus?: boolean;
  onClick?: (event: MouseEvent<HTMLButtonElement>) => void;
  className?: string;
  /** 名字后面的小标记（详情里「AI 放的」）：自己是一颗小按钮，label 是悬停说明、读屏软件也念它；只在有 × 的胶囊上用 */
  mark?: { icon: IconName; label: string; onClick(): void };
  /** 几个里挑一个的（拿不准的放进哪一类）：挑中的那颗是强调色 */
  pressed?: boolean;
  /** 还没定的（详情里「可能是 …」）：不垫底、描一圈虚线 */
  unsure?: boolean;
  /** 名字的悬停说明：点了不是去看它、是做一件事时写做什么；只在名字能点、有 × 的胶囊上用 */
  nameTip?: string;
  children: ReactNode;
} & (
  | { onRemove?: undefined; removeLabel?: undefined }
  /** removeLabel：× 是去掉什么（读屏软件念，悬停说明也出它），比如「移除分类：工具」 */
  | { onRemove: () => void; removeLabel: string }
);

/** 按下时不把焦点挪过来 */
const stay = (event: MouseEvent) => event.preventDefault();

export function Tag({ icon, lead: leading, keepFocus = false, onClick, onRemove, removeLabel, className, mark, pressed, unsure, nameTip, children }: TagProps) {
  const lead = leading ?? (icon && <Icon name={icon} size="sm" />);
  const down = keepFocus ? stay : undefined;
  const avatar = leading ? 'avatar' : undefined;
  const name = <span className="tag-label">{children}</span>;
  if (!onRemove) {
    return onClick ? (
      <button type="button" className={cx('tag part-focus', className)} data-lead={avatar} aria-pressed={pressed} onMouseDown={down} onClick={onClick}>
        {lead}
        {name}
      </button>
    ) : (
      <span className={cx('tag', className)} data-lead={avatar}>
        {lead}
        {name}
      </span>
    );
  }
  return (
    <span className={cx('tag', className)} data-has-x="" data-unsure={unsure ? '' : undefined} data-lead={avatar}>
      {lead}
      {onClick ? (
        <button type="button" className="tag-name part-focus" {...(nameTip ? tipProps(nameTip) : {})} onMouseDown={down} onClick={onClick}>
          {name}
        </button>
      ) : (
        name
      )}
      {mark && (
        <button
          type="button" className="tag-x part-focus" data-mark="" aria-label={mark.label} {...tipProps(mark.label)}
          onMouseDown={down} onClick={mark.onClick}
        >
          <Icon name={mark.icon} size="sm" />
        </button>
      )}
      <button type="button" className="tag-x part-focus" aria-label={removeLabel} {...tipProps(removeLabel)} onMouseDown={down} onClick={onRemove}>
        <Icon name="close" size="sm" />
      </button>
    </span>
  );
}

/** 「＋ 标签」：同一个胶囊，虚一点（不垫底、只描一圈细边）。pressed：正在从下面挑这一种（底下的框的「＋作者」），垫灰、不用强调色 */
export function AddTag({
  onClick,
  pressed,
  keepFocus = false,
  children,
}: {
  onClick: (event: MouseEvent<HTMLButtonElement>) => void;
  pressed?: boolean;
  keepFocus?: boolean;
  children: ReactNode;
}) {
  return (
    <button type="button" className="tag part-focus" data-add="" aria-pressed={pressed} onMouseDown={keepFocus ? stay : undefined} onClick={onClick}>
      <Icon name="plus" size="sm" />
      <span className="tag-label">{children}</span>
    </button>
  );
}

/** 数字胶囊：白底上是浅灰底灰字，数字等宽。侧栏和列表行里的数字不包胶囊、只写淡字，不用它 */
export function Count({ value, className }: { value: number; className?: string }) {
  return (
    <span className={cx('count', className)}>
      {value}
    </span>
  );
}
