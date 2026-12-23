// 小面板（DESIGN.md「零件」，docs/adr/0003 菜单自己画的那一套）：浅色玻璃，贴着打开它的按钮下方展开，放不下翻到上面；
// 里面画什么由开它的给（放进分类：上面一个搜索框，下面勾选的一列）。和菜单一样同一时间只开一个、出现时轻轻放大淡入、关的时候淡出；
// 点外面、Esc、窗口大小变了、窗口失去焦点、外面滚动得打开它的按钮挪了位置都关（列表自己微调滚动位置、按钮没动时不关）；
// 关的时候焦点还在面板里的，还给打开它的按钮。
// 里面的东西变高变矮（打字筛掉几行）时跟着重新摆。一打开焦点就在里面第一个输入框（没有就是面板自己），不用先点一下才能打字。
import { useEffect, useLayoutEffect, useRef } from 'react';
import { isComposing } from '../composing';
import { tokenPx } from '../cssToken';
import { closeFloat, goneMenu, type OpenPanel } from './floatStore';
import { placeBelow } from './placement';
import './menu.css';
import './panel.css';

export function PanelView({ panel, leaving }: { panel: OpenPanel; leaving: boolean }) {
  const box = useRef<HTMLDivElement>(null);

  useLayoutEffect(() => {
    const el = box.current;
    if (!el) return;
    const place = () => {
      if (!panel.at.isConnected) return;
      const view = { width: document.documentElement.clientWidth, height: document.documentElement.clientHeight };
      const r = panel.at.getBoundingClientRect();
      const placed = placeBelow({ left: r.left, top: r.top, width: r.width, height: r.height }, { width: el.offsetWidth, height: el.offsetHeight }, view, {
        align: panel.align,
        gap: tokenPx('--sp-6'),
        margin: tokenPx('--sp-8'),
      });
      el.style.left = `${placed.left}px`;
      el.style.top = `${placed.top}px`;
      el.style.transformOrigin = placed.origin;
      el.dataset.placed = '';
    };
    place();
    // 摆好、看得见了才聚焦（还藏着的时候聚焦不上）
    if (!leaving && !el.contains(document.activeElement)) (el.querySelector<HTMLElement>('input, textarea') ?? el).focus({ preventScroll: true });
    if (leaving) return;
    const watch = new ResizeObserver(place);
    watch.observe(el);
    return () => watch.disconnect();
  }, [panel, leaving]);

  useEffect(() => {
    if (leaving) return;
    const inside = (target: EventTarget | null) => target instanceof Node && !!box.current?.contains(target);
    const down = (event: PointerEvent) => {
      // 点打开它的按钮：按钮的点击自己会收起（openPanel 认得同一颗按钮）
      if (inside(event.target) || (event.target instanceof Node && panel.at.contains(event.target))) return;
      closeFloat();
    };
    const key = (event: KeyboardEvent) => {
      // 拼音打到一半按 Esc 是取消拼音，不关面板
      if (event.key !== 'Escape' || isComposing(event)) return;
      // 只关面板：详情、侧栏这些别跟着退
      event.preventDefault();
      event.stopPropagation();
      closeFloat();
    };
    const shut = () => closeFloat({ instant: true });
    // 打开它的按钮在哪：外面滚动了、它挪了才关
    const from = panel.at.getBoundingClientRect();
    const scroll = (event: Event) => {
      if (inside(event.target)) return;
      const now = panel.at.getBoundingClientRect();
      if (!panel.at.isConnected || Math.abs(now.top - from.top) > 1 || Math.abs(now.left - from.left) > 1) closeFloat();
    };
    document.addEventListener('pointerdown', down, true);
    document.addEventListener('keydown', key, true);
    document.addEventListener('scroll', scroll, true);
    window.addEventListener('resize', shut);
    window.addEventListener('blur', shut);
    return () => {
      document.removeEventListener('pointerdown', down, true);
      document.removeEventListener('keydown', key, true);
      document.removeEventListener('scroll', scroll, true);
      window.removeEventListener('resize', shut);
      window.removeEventListener('blur', shut);
    };
  }, [leaving, panel.at]);

  useEffect(() => {
    const anchor = panel.at;
    if (leaving) {
      const focusInside = !!box.current?.contains(document.activeElement);
      if ((focusInside || document.activeElement === document.body) && panel.returnFocus?.isConnected) panel.returnFocus.focus({ preventScroll: true });
      return;
    }
    anchor.setAttribute('aria-haspopup', 'dialog');
    anchor.setAttribute('aria-expanded', 'true');
    return () => anchor.setAttribute('aria-expanded', 'false');
  }, [leaving, panel]);

  return (
    <div
      ref={box}
      className="panel"
      role="dialog"
      aria-label={panel.label}
      tabIndex={-1}
      data-leaving={leaving || undefined}
      onAnimationEnd={(event) => {
        if (leaving && event.target === event.currentTarget) goneMenu(panel.id);
      }}
    >
      {panel.content(() => closeFloat({ only: panel.id }))}
    </div>
  );
}
