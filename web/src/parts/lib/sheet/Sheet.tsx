// 弹出窗口（DESIGN.md「零件」弹出窗口，照新原型 浮层.js 的 sheet）：照 Mac 的 sheet，从工具栏那一条下面滑下来，背后压暗；没有右上角的叉，用按钮或 Esc 关。
// 键盘和 Mac 一样：一打开焦点就在窗口里；↩ 是右下角的蓝色按钮（输入框里的回车归输入框自己，比如加标签）；Tab、⇧Tab 只在窗口里面转；关掉后焦点回到原处。
// 窗口里点开的菜单、确认框在它上面，那时键盘先归它们。开着时窗口那一级的快捷键都不算（layerOpen）。点背后压暗的地方关掉。
// width：normal（快捷键一览这种）、narrow（了解更多）、wide（整理备份）；steps：几步换着显示的，窗口定一个高，换步时不忽高忽低、底下的按钮不跳（一步一块包在 sheet-stage 里：撑满、换一步时滑进来）。
// 关的时候先放完收上去的动画再拿掉（open 变成 false 以后还画几帧）。
import { useEffect, useLayoutEffect, useRef, useState, type ReactNode } from 'react';
import { createPortal } from 'react-dom';
import { confirmStore } from '../confirm/confirmStore';
import { floatStore } from '../float/floatStore';
import { tokenMs, tokenPx, tokenText } from '../cssToken';
import { animate } from '../motion';
import { sheetOpened } from './sheetOpen';
import { useScrollEdges } from './useScrollEdges';
import './sheet.css';
import { isComposing } from '../composing';

export interface SheetProps {
  open: boolean;
  onClose(): void;
  /** 标题（页头左边；不放图标，待定第 35 张） */
  title: ReactNode;
  /** 页头右边（整理备份的步骤条） */
  aside?: ReactNode;
  /** 底下那一排按钮；蓝色那颗（Button variant="primary"）是 ↩ */
  foot: ReactNode;
  width?: 'normal' | 'narrow' | 'wide';
  steps?: boolean;
  bodyClassName?: string;
  children: ReactNode;
}

const FOCUSABLE = 'button:not(:disabled), input:not(:disabled), textarea:not(:disabled), select:not(:disabled), summary, [tabindex="0"]';
const TYPING = /^(INPUT|TEXTAREA|SELECT)$/;

export function Sheet({ open, onClose, title, aside, foot, width = 'normal', steps = false, bodyClassName, children }: SheetProps) {
  const [shown, setShown] = useState(open);
  const wrap = useRef<HTMLDivElement>(null);
  const panel = useRef<HTMLDivElement>(null);
  const middle = useRef<HTMLDivElement>(null);
  const was = useRef<Element | null>(null);
  const close = useRef(onClose);
  close.current = onClose;
  if (open && !shown) setShown(true);
  useScrollEdges(panel, middle, shown);

  // 打开：记下原来的焦点、焦点放进窗口、滑下来
  useLayoutEffect(() => {
    if (!open || !panel.current || !wrap.current) return;
    was.current = document.activeElement;
    panel.current.focus({ preventScroll: true });
    const timing = { duration: tokenMs('--t-layout'), easing: tokenText('--ease-layout') };
    animate(wrap.current, [{ backgroundColor: 'transparent' }, { backgroundColor: tokenText('--c-backdrop') }], timing);
    animate(panel.current, [{ opacity: 0, transform: `translateY(${tokenPx('--sheet-in-y')}px)` }, { opacity: 1, transform: 'none' }], timing);
    return sheetOpened();
  }, [open]);

  // 关上：收上去，放完再拿掉；焦点还给原处
  useEffect(() => {
    if (open || !shown) return;
    const box = wrap.current;
    const body = panel.current;
    if (!box || !body) return setShown(false);
    const back = was.current;
    if (back instanceof HTMLElement && back.isConnected && (body.contains(document.activeElement) || document.activeElement === document.body)) back.focus({ preventScroll: true });
    const timing = { duration: tokenMs('--t-control'), easing: tokenText('--ease-out'), fill: 'forwards' as const };
    animate(box, [{ backgroundColor: tokenText('--c-backdrop') }, { backgroundColor: 'transparent' }], timing);
    const out = animate(body, [{ opacity: 1, transform: 'none' }, { opacity: 0, transform: `translateY(${tokenPx('--sheet-out-y')}px)` }], timing);
    let done = false;
    const gone = () => {
      if (done) return;
      done = true;
      setShown(false);
    };
    void out.finished.then(gone, gone);
    // 动画没放（窗口在后台、减少动态效果时也可能不到）也要拿掉
    const timer = setTimeout(gone, tokenMs('--t-control') + 200);
    return () => clearTimeout(timer);
  }, [open, shown]);

  // 键盘：Esc 关、↩ 按蓝色那颗、Tab 只在窗口里转
  useEffect(() => {
    if (!open) return;
    const key = (event: KeyboardEvent) => {
      const box = panel.current;
      // 拼音打到一半按的 Esc、↩ 是给输入法的（取消拼音、上屏），不关窗口、不按蓝色那颗
      if (!box || floatStore.snapshot().open || confirmStore.snapshot().open || isComposing(event)) return;
      if (event.key === 'Escape') {
        event.preventDefault();
        event.stopPropagation();
        close.current();
      } else if (event.key === 'Enter' && !event.repeat && !(event.target instanceof Element && TYPING.test(event.target.tagName))) {
        const primary = box.querySelector<HTMLButtonElement>('.sheet-foot [data-variant="primary"]:not(:disabled):not([aria-disabled="true"])');
        if (!primary) return;
        event.preventDefault();
        event.stopPropagation();
        primary.click();
      } else if (event.key === 'Tab') {
        const all = [...box.querySelectorAll<HTMLElement>(FOCUSABLE)].filter((el) => el.offsetParent !== null);
        if (!all.length) return event.preventDefault();
        const at = all.indexOf(document.activeElement as HTMLElement);
        const edge = event.shiftKey ? at <= 0 : at === all.length - 1 || at < 0;
        if (!edge) return;
        event.preventDefault();
        all[event.shiftKey ? all.length - 1 : 0]!.focus();
      }
    };
    window.addEventListener('keydown', key, true);
    return () => window.removeEventListener('keydown', key, true);
  }, [open]);

  if (!shown) return null;
  return createPortal(
    <div
      ref={wrap}
      className="sheet-wrap"
      data-leaving={open ? undefined : ''}
      onMouseDown={(event) => {
        if (event.target === event.currentTarget) close.current();
      }}
    >
      <div ref={panel} className="sheet" role="dialog" aria-modal="true" aria-label={typeof title === 'string' ? title : undefined} tabIndex={-1} data-width={width} data-steps={steps || undefined}>
        <div className="sheet-head">
          <div className="sheet-title">{title}</div>
          {aside}
        </div>
        <div ref={middle} className={bodyClassName ? `sheet-body ${bodyClassName}` : 'sheet-body'}>{children}</div>
        <div className="sheet-foot">{foot}</div>
      </div>
    </div>,
    document.body,
  );
}
