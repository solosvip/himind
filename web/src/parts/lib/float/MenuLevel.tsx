// 菜单的一层（根菜单、每个下一级各是一层）：量好自己多大，再照规矩摆到窗口里（docs/adr/0003：靠窗口边时往里弹）。
// 摆好之前不显示（data-placed），免得在左上角闪一下。
import { useLayoutEffect, useRef, type PointerEvent, type RefObject } from 'react';
import { tokenPx } from '../cssToken';
import { goneMenu, type OpenMenu } from './floatStore';
import { MenuChoices } from './MenuChoices';
import { MenuItem } from './MenuItem';
import { hasChecks, type MenuEntry } from './menuModel';
import { placeAbove, placeAtPoint, placeBelow, placeSubmenu, type Box, type Placed } from './placement';

export function MenuLevel({
  menu,
  level,
  entries,
  cur,
  openFrom,
  from,
  idPrefix,
  leaving,
  boxes,
  onHover,
  onAim,
  onLeave,
  onRun,
}: {
  menu: OpenMenu;
  level: number;
  entries: readonly MenuEntry[];
  /** 高亮的那一项（-1 是都不亮） */
  cur: number;
  /** 这一层里打开了下一级的那一项 */
  openFrom: number;
  /** 上一层里打开这一层的那一项 */
  from: number;
  idPrefix: string;
  leaving: boolean;
  boxes: RefObject<(HTMLDivElement | null)[]>;
  onHover: (level: number, index: number, event: PointerEvent<HTMLElement>) => void;
  onAim: (level: number, index: number, event: PointerEvent<HTMLElement>) => void;
  onLeave: (level: number) => void;
  onRun: (level: number, index: number, byKey: boolean) => void;
}) {
  const box = useRef<HTMLDivElement | null>(null);
  const checks = hasChecks(entries);

  useLayoutEffect(() => {
    const el = box.current;
    // 右边要和控制栏对齐的：宽凑成整数（字的宽带小数，不凑右边会差半个像素）
    if (el && menu.above) el.style.minWidth = `${Math.ceil(parseFloat(getComputedStyle(el).width))}px`;
    const placed = el && place(el, menu, level, from, boxes.current);
    if (!el || !placed) return;
    el.style.left = `${placed.left}px`;
    el.style.top = `${placed.top}px`;
    el.style.transformOrigin = placed.origin;
    el.dataset.placed = '';
  }, [menu, level, from, boxes]);

  useLayoutEffect(
    () => () => {
      if (boxes.current[level] === box.current) boxes.current[level] = null;
    },
    [boxes, level],
  );

  return (
    <div
      ref={(el) => {
        box.current = el;
        if (el) boxes.current[level] = el;
      }}
      className="menu"
      data-tone={menu.tone === 'dark' ? 'dark' : undefined}
      role="menu"
      tabIndex={-1}
      data-leaving={leaving || undefined}
      aria-activedescendant={cur >= 0 ? `${idPrefix}${cur}` : undefined}
      onPointerLeave={() => onLeave(level)}
      onAnimationEnd={(event) => {
        if (leaving && level === 0 && event.target === event.currentTarget) goneMenu(menu.id);
      }}
    >
      {entries.map((entry, index) =>
        entry.kind === 'separator' ? (
          <div key={index} className="menu-sep" role="separator" />
        ) : entry.kind === 'heading' ? (
          <div key={index} className="menu-head" data-indent={checks || undefined} role="presentation">
            {entry.label}
          </div>
        ) : entry.kind === 'choices' ? (
          <MenuChoices key={index} id={`${idPrefix}${index}`} index={index} entry={entry} highlighted={index === cur} onPointerMove={(event) => onHover(level, index, event)} />
        ) : (
          <MenuItem
            key={index}
            id={`${idPrefix}${index}`}
            index={index}
            entry={entry}
            checks={checks}
            highlighted={index === cur}
            open={index === openFrom}
            onPointerMove={(event) => onHover(level, index, event)}
            onPointerLeave={(event) => entry.submenu && onAim(level, index, event)}
            onClick={() => onRun(level, index, false)}
          />
        ),
      )}
    </div>
  );
}

function place(el: HTMLElement, menu: OpenMenu, level: number, from: number, boxes: (HTMLDivElement | null)[]): Placed | null {
  const view = { width: document.documentElement.clientWidth, height: document.documentElement.clientHeight };
  const size = { width: el.offsetWidth, height: el.offsetHeight };
  const margin = tokenPx('--sp-8');
  if (level === 0) {
    if (menu.at instanceof HTMLElement && menu.above) {
      // 横着贴按钮，竖着让开整条控制栏
      const button = resting(menu.at), edge = resting(menu.above);
      return placeAbove({ ...edge, left: button.left, width: edge.left + edge.width - button.left }, size, view, { align: 'end', gap: tokenPx('--sp-6'), margin });
    }
    return menu.at instanceof HTMLElement
      ? placeBelow(rect(menu.at), size, view, { align: menu.align, gap: tokenPx('--sp-6'), margin })
      : placeAtPoint(menu.at, size, view, { margin });
  }
  const parent = boxes[level - 1];
  const item = parent?.querySelector<HTMLElement>(`[data-index="${from}"]`);
  if (!parent || !item) return null;
  const paddingTop = parseFloat(getComputedStyle(el).paddingTop) || 0;
  const box = settled(parent);
  // 那一行在停稳的上一级里的位置（它直接挂在上一级下面时；不是的话照屏幕上量）
  const itemTop = item.offsetParent === parent ? box.top + item.offsetTop - parent.scrollTop : item.getBoundingClientRect().top;
  // 往上展开的（播放器的「⋯」）：下一级的底边不低过上一级的，不盖住控制栏
  const floor = menu.above ? box.top + box.height : undefined;
  return placeSubmenu(box, itemTop, size, view, { overlap: tokenPx('--sp-4'), paddingTop, margin, floor });
}

// 上一级停稳时在哪：它可能还在出来的动画里（从角上放大），屏幕上量到的比停稳时小一圈、偏向那一角，
// 照它摆的下一级就差一两个像素、停在那儿不再挪（待定第 170 张）。摆好的菜单位置写在 left、top 上，算出来的宽高不带动画
function settled(el: HTMLElement): Box {
  const left = parseFloat(el.style.left), top = parseFloat(el.style.top);
  if (Number.isNaN(left) || Number.isNaN(top)) return rect(el);
  // offsetWidth、offsetHeight 凑成整数，量出来的带小数（菜单是 border-box，宽高就是外框）
  const size = getComputedStyle(el);
  return { left, top, width: parseFloat(size.width), height: parseFloat(size.height) };
}

// 滑到头以后在哪：它或外面几层可能正在滑（播放器的控制栏从底下 8 像素处滑上来），照这一刻量到的摆，它滑到位了菜单不跟着挪，
// 中间那道缝就没了（待定第 218 张）。正在滑的那几层，把这一刻挪了多少换成滑到头挪多少
function resting(el: HTMLElement): Box {
  const box = rect(el);
  for (let at: HTMLElement | null = el; at; at = at.parentElement) {
    const slide = at.getAnimations().find((one) => one instanceof CSSTransition && one.transitionProperty === 'translate');
    if (!(slide?.effect instanceof KeyframeEffect)) continue;
    const now = shift(getComputedStyle(at).translate), end = shift(slide.effect.getKeyframes().at(-1)?.translate);
    box.left += end.x - now.x;
    box.top += end.y - now.y;
  }
  return box;
}

/** 「0px 8px」挪了多少；「none」、没写的是没挪 */
function shift(translate: unknown): { x: number; y: number } {
  const [x, y] = String(translate).split(' ').map((one) => parseFloat(one) || 0);
  return { x: x ?? 0, y: y ?? 0 };
}

const rect = (el: Element): Box => {
  const r = el.getBoundingClientRect();
  return { left: r.left, top: r.top, width: r.width, height: r.height };
};
