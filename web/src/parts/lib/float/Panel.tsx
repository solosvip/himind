// 小面板（DESIGN.md「零件」，docs/adr/0003 菜单自己画的那一套）：浅色玻璃，贴着打开它的按钮下方展开，放不下翻到上面；
// 从右键打开的（spot）贴着点的那一格，不盖住它，开着时给它画一圈；
// 里面画什么由开它的给（放进分类：上面一个搜索框，下面勾选的一列）。和菜单一样同一时间只开一个、出现时轻轻放大淡入、关的时候淡出；
// 点外面、Esc、窗口大小变了、窗口失去焦点（stays 的不关）、打开它的按钮跟着滚走了都关（和菜单同一套，useShut）；
// 关的时候焦点还在面板里的，还给打开它的按钮。
// 里面的东西变高变矮（打字筛掉几行）时跟着重新摆，原来在哪边还在哪边。一打开焦点就在里面第一个输入框（没有就是面板自己），不用先点一下才能打字。
import { useEffect, useLayoutEffect, useRef } from 'react';
import { isComposing } from '../composing';
import { tokenPx } from '../cssToken';
import { closeFloat, goneMenu, type OpenPanel } from './floatStore';
import { placeBelow, placeBeside, type Box } from './placement';
import { useShut } from './useShut';
import './menu.css';
import './panel.css';

export function PanelView({ panel, leaving }: { panel: OpenPanel; leaving: boolean }) {
  const box = useRef<HTMLDivElement>(null), { at, spot, align } = panel;

  useLayoutEffect(() => {
    const el = box.current;
    // 正在收的留在原处：贴着的那一格可能已经挪了
    if (!el || leaving) return;
    let side: number | undefined, up = false;
    const place = () => {
      if (!at.isConnected) return;
      const view = { width: document.documentElement.clientWidth, height: document.documentElement.clientHeight };
      const by: Box = at.getBoundingClientRect(), size = { width: el.offsetWidth, height: el.offsetHeight };
      // 贴着一格的：那一圈画在格子外面，给它让出来
      const room = { gap: tokenPx(spot ? '--sp-12' : '--sp-6'), margin: tokenPx('--sp-8') };
      const beside = spot && placeBeside(by, size, view, { ...room, x: spot.x, was: side });
      const placed = beside ?? placeBelow(by, size, view, { ...room, align, up });
      side = beside?.side;
      up = placed.origin.startsWith('bottom');
      el.style.left = `${placed.left}px`;
      el.style.top = `${placed.top}px`;
      el.style.transformOrigin = placed.origin;
      el.dataset.placed = '';
    };
    place();
    // 摆好、看得见了才聚焦（还藏着的时候聚焦不上）
    if (!el.contains(document.activeElement)) (el.querySelector<HTMLElement>('input, textarea') ?? el).focus({ preventScroll: true });
    const watch = new ResizeObserver(place);
    watch.observe(el);
    return () => watch.disconnect();
  }, [at, spot, align, leaving]);

  useEffect(() => {
    if (leaving) return;
    const key = (event: KeyboardEvent) => {
      // 拼音打到一半按 Esc 是取消拼音，不关面板
      if (event.key !== 'Escape' || isComposing(event)) return;
      // 只关面板：详情、侧栏这些别跟着退
      event.preventDefault();
      event.stopPropagation();
      closeFloat();
    };
    document.addEventListener('keydown', key, true);
    return () => document.removeEventListener('keydown', key, true);
  }, [leaving]);
  useShut({ leaving, opener: spot ? null : at, anchor: at, inside: (node) => !!box.current?.contains(node), stays: panel.stays });

  useEffect(() => {
    if (leaving) {
      const focusInside = !!box.current?.contains(document.activeElement);
      if ((focusInside || document.activeElement === document.body) && panel.returnFocus?.isConnected) panel.returnFocus.focus({ preventScroll: true });
      return;
    }
    if (spot) {
      at.setAttribute('data-context', '');
      return () => at.removeAttribute('data-context');
    }
    at.setAttribute('aria-haspopup', 'dialog');
    at.setAttribute('aria-expanded', 'true');
    return () => at.setAttribute('aria-expanded', 'false');
  }, [leaving, panel, at, spot]);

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
