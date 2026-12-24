// 玻璃上的白按钮（DESIGN.md「零件」①②③）：一颗白胶囊里装一个或几个按钮。
// 只有图标的格子是正圆，说明写在 label 里（读屏软件念它，悬停说明也出它）；写字的格子可以带图标。
// 开关一类的格子（标星、已拆解）给 pressed：按下去是强调色，标星用星标金（tone="star"）。在做（busy）时图标换成呼吸的小点，点了不算。
// 只有图标、要说清「现在是哪一种」的格子（文件的排法）给 trail：前面的图标说这是什么，后面的说现在是哪一种，放在一样宽的格子里，换了按钮不变宽。
import type { ButtonHTMLAttributes, ReactNode } from 'react';
import { Icon, type IconName, type IconSize } from '../../icons';
import { busyProps } from './busy';
import { cx } from './cx';
import { StatusDot } from './StatusDot';
import { tipProps } from './tip';
import './capsule.css';
import './focus.css';

export function Capsule({ label, className, children }: { label?: string; className?: string; children: ReactNode }) {
  return (
    <div className={cx('capsule', className)} role={label ? 'group' : undefined} aria-label={label}>
      {children}
    </div>
  );
}

/** 胶囊组里的竖分隔：只在两组按钮管不同的事时用 */
export function CapSeparator() {
  return <span className="capsule-sep" role="separator" aria-orientation="vertical" />;
}

type CapButtonBase = Omit<ButtonHTMLAttributes<HTMLButtonElement>, 'type' | 'children'> & {
  icon?: IconName;
  /** 图标多大：不写的话只有图标的格子是大的、带字的是中的 */
  iconSize?: IconSize;
  /** 开关一类的格子：现在开着没有（会写进 aria-pressed） */
  pressed?: boolean;
  tone?: 'accent' | 'star';
  /** primary：强调色底白字（只给写字的格子） */
  variant?: 'plain' | 'primary';
  shortcut?: string;
  busy?: boolean;
  /** 跟在图标后面的第二个图标（现在是哪一种） */
  trail?: IconName;
};

export type CapButtonProps = CapButtonBase & ({ label: string; children?: undefined } | { label?: string; children: ReactNode });

export function CapButton(props: CapButtonProps) {
  const { icon, iconSize, label, pressed, tone = 'accent', variant = 'plain', shortcut, busy = false, trail, className, onClick, children, ...rest } = props;
  const text = children !== undefined;
  return (
    <button
      {...rest}
      type="button"
      className={cx('cap-button part-focus', className)}
      data-text={text || undefined}
      data-trail={trail ? '' : undefined}
      data-tone={tone}
      data-variant={variant}
      aria-pressed={pressed}
      aria-label={text ? undefined : label}
      {...tipProps(label, shortcut)}
      {...busyProps(busy, onClick, rest['aria-disabled'])}
    >
      {busy ? <StatusDot state="running" /> : icon && <Icon name={icon} size={iconSize ?? (text || trail ? 'md' : 'lg')} />}
      {trail && (
        <span className="cap-trail">
          <Icon name={trail} size="md" />
        </span>
      )}
      {children}
    </button>
  );
}
