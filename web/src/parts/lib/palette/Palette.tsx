// 弹在窗口上方正中的面板（DESIGN.md「零件」：搜索面板、⌘K 共用这一个框，第 18 张工单起；新原型 样式-列表.css 的 palette）：
// 浮起来的玻璃，背后不压暗；点面板外面关掉。出来时从上面一点落下来、从小一点放大到原样，关的时候淡出画完才拿掉。
// 开着时窗口那一级的手势、列表的按键不接（layerOpen）；一次只开一个，开新的时开着的那个关上（paletteOpen）。
// 里面放什么由用的地方拼：顶上一行（PaletteTop）、下面一列（PaletteList、PaletteHeading 组名、PaletteRow）、底下一行按键说明（PaletteFoot、Keycap）。
// 按键（↑↓、↩、Esc）由用的地方在输入框上接。
import { useEffect, useRef, useState, type HTMLAttributes, type ReactNode } from 'react';
import { createPortal } from 'react-dom';
import { cx } from '../cx';
import { useGoneFallback } from '../useGoneFallback';
import { paletteOpened } from './paletteOpen';
import './palette.css';

export interface PaletteProps {
  open: boolean;
  /** 点了面板外面 */
  onClose(): void;
  /** 读屏软件念的名字（「搜索」） */
  label: string;
  className?: string;
  children: ReactNode;
}

export function Palette({ open, onClose, label, className, children }: PaletteProps) {
  // 关上以后还留着画淡出，画完才拿掉
  const [present, setPresent] = useState(open);
  if (open && !present) setPresent(true);
  const leaving = present && !open;
  useGoneFallback(leaving, () => setPresent(false));
  const close = useRef(onClose);
  close.current = onClose;
  useEffect(() => {
    if (!open) return;
    return paletteOpened(() => close.current());
  }, [open]);
  if (!present) return null;
  return createPortal(
    <div
      className="palette-wrap"
      data-leaving={leaving || undefined}
      onMouseDown={(event) => {
        if (event.target === event.currentTarget) onClose();
      }}
    >
      <div
        className={cx('palette', className)}
        role="dialog"
        aria-label={label}
        onAnimationEnd={(event) => {
          if (leaving && event.target === event.currentTarget) setPresent(false);
        }}
      >
        {children}
      </div>
    </div>,
    document.body,
  );
}

/** 顶上一行：左边一个大图标，后面是大字输入行（BigInput） */
export function PaletteTop({ className, children }: { className?: string; children: ReactNode }) {
  return <div className={cx('palette-top', className)}>{children}</div>;
}

/** 下面一列：多了在里面滚；没东西时不占地方 */
export function PaletteList({ className, children }: { className?: string; children: ReactNode }) {
  return (
    <div className={cx('palette-list', className)} role="listbox">
      {children}
    </div>
  );
}

/** 一组的名字（⌘K 的「操作」「作者 · 3」，也可能是一条内容的开头：一行，太长截掉） */
export function PaletteHeading({ children, ...rest }: HTMLAttributes<HTMLDivElement>) {
  return (
    <div className="palette-h" {...rest}>
      {children}
    </div>
  );
}

export interface PaletteRowProps {
  /** 左边格子里的：图标或头像 */
  lead: ReactNode;
  /** 头像不垫底色 */
  avatar?: boolean;
  title: ReactNode;
  /** 右边灰字：这是哪一种（「作者 · X」「分类」） */
  sub?: ReactNode;
  /** 名字下面一行灰字（⌘K：「X · 3 条 · @amu_tools」） */
  note?: ReactNode;
  /** 右边一颗键帽：这件事平时按什么（⌘K 里对开着的这条做的事） */
  shortcut?: string;
  /** ↑↓ 挑着的这一行 */
  hi: boolean;
  onPick(): void;
  /** 鼠标移到这一行上：挑着它 */
  onHover(): void;
}

export function PaletteRow({ lead, avatar = false, title, sub, note, shortcut, hi, onPick, onHover }: PaletteRowProps) {
  return (
    <button
      type="button"
      className="palette-row"
      role="option"
      aria-selected={hi}
      data-hi={hi || undefined}
      ref={(el) => {
        if (hi) el?.scrollIntoView({ block: 'nearest' });
      }}
      // 点一行不把焦点从输入框挪走：接着打字
      onMouseDown={(event) => event.preventDefault()}
      onClick={onPick}
      onMouseMove={() => {
        if (!hi) onHover();
      }}
    >
      <span className="palette-ic" data-avatar={avatar || undefined}>
        {lead}
      </span>
      {note ? (
        <span className="palette-text">
          <span className="palette-t">{title}</span>
          <span className="palette-note">{note}</span>
        </span>
      ) : (
        <span className="palette-t">{title}</span>
      )}
      {sub && <span className="palette-sub">{sub}</span>}
      {shortcut && <Keycap>{shortcut}</Keycap>}
    </button>
  );
}

/** 一列里什么都没有时的一句话（「没有匹配的作者」） */
export function PaletteEmpty({ children }: { children: ReactNode }) {
  return <div className="palette-empty">{children}</div>;
}

/** 底下一行：按键说明 */
export function PaletteFoot({ children }: { children: ReactNode }) {
  return (
    <div className="palette-foot" aria-hidden="true">
      {children}
    </div>
  );
}

/** 一颗键帽 */
export function Keycap({ children }: { children: ReactNode }) {
  return <kbd className="keycap">{children}</kbd>;
}
