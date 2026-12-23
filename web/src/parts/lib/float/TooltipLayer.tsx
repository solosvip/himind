// 悬停说明（DESIGN.md「零件」）：深灰小条，出在按钮正下方居中，下面放不下就放上方，左右不出窗口；快捷键用更淡的字跟在后面。
// 鼠标停 0.6 秒才出（系统自带的要等一秒多）；出过一个后 0.3 秒之内挪到别的按钮，马上换过去、不再等；
// 按下鼠标、滚动、按键、窗口失去焦点时立刻收起；点过的按钮，鼠标离开之前不再出。菜单开着时不出。
// 只管写了 data-tip 的按钮（零件里只有图标的按钮都写了，见 tip.ts）；整块区域上的说明留给系统的慢提示（title），免得鼠标划过到处冒。
import { useEffect, useLayoutEffect, useRef, useState } from 'react';
import { createPortal } from 'react-dom';
import { tokenPx } from '../cssToken';
import { anyOpen } from './floatStore';
import { placeBelow } from './placement';
import './tooltip.css';

const DELAY_MS = 600;
const WARM_MS = 300;

type Tip = { text: string; key?: string; anchor: HTMLElement };

const tipTarget = (node: EventTarget | null) => (node instanceof Element ? node.closest<HTMLElement>('button[data-tip]') : null);
const within = (el: HTMLElement | null, node: EventTarget | null) => !!el && node instanceof Node && el.contains(node);

export function TooltipLayer() {
  const [tip, setTip] = useState<Tip | null>(null);
  const [on, setOn] = useState(false);
  const box = useRef<HTMLDivElement>(null);

  useEffect(() => {
    let current: HTMLElement | null = null;
    let quiet: HTMLElement | null = null; // 点过的按钮：鼠标离开之前不再出
    let timer = 0;
    let lastHide = 0;
    let shown = false;
    const show = (el: HTMLElement) => {
      const text = el.dataset.tip;
      if (!text || !el.isConnected || anyOpen()) return;
      shown = true;
      setTip({ text, key: el.dataset.tipKey, anchor: el });
      setOn(true);
    };
    const hide = () => {
      window.clearTimeout(timer);
      current = null;
      if (shown) lastHide = performance.now();
      shown = false;
      setOn(false);
    };
    const over = (event: PointerEvent) => {
      if (event.pointerType !== 'mouse') return;
      const el = tipTarget(event.target);
      if (el === current || (el && el === quiet)) return;
      if (current) hide();
      if (!el || (el as HTMLButtonElement).disabled) return;
      current = el;
      if (performance.now() - lastHide < WARM_MS) show(el);
      else timer = window.setTimeout(() => current === el && show(el), DELAY_MS);
    };
    const out = (event: PointerEvent) => {
      if (quiet && !within(quiet, event.relatedTarget)) quiet = null;
      if (current && !within(current, event.relatedTarget)) hide();
    };
    const down = (event: PointerEvent) => {
      quiet = current ?? tipTarget(event.target);
      hide();
      lastHide = 0;
    };
    const gone = () => current && !current.isConnected && hide(); // 按钮被重画掉了，说明跟着收起
    document.addEventListener('pointerover', over, true);
    document.addEventListener('pointerout', out, true);
    document.addEventListener('pointerdown', down, true);
    document.addEventListener('pointermove', gone, true);
    window.addEventListener('scroll', hide, true);
    window.addEventListener('keydown', hide, true);
    window.addEventListener('blur', hide);
    return () => {
      window.clearTimeout(timer);
      document.removeEventListener('pointerover', over, true);
      document.removeEventListener('pointerout', out, true);
      document.removeEventListener('pointerdown', down, true);
      document.removeEventListener('pointermove', gone, true);
      window.removeEventListener('scroll', hide, true);
      window.removeEventListener('keydown', hide, true);
      window.removeEventListener('blur', hide);
    };
  }, []);

  // 摆在按钮正下方居中；下面放不下就放上方（placeBelow 会翻）
  useLayoutEffect(() => {
    const el = box.current;
    if (!tip || !el) return;
    const r = tip.anchor.getBoundingClientRect();
    const placed = placeBelow(
      { left: r.left, top: r.top, width: r.width, height: r.height },
      { width: el.offsetWidth, height: el.offsetHeight },
      { width: document.documentElement.clientWidth, height: document.documentElement.clientHeight },
      { align: 'center', gap: tokenPx('--sp-6'), margin: tokenPx('--sp-8') },
    );
    el.style.left = `${placed.left}px`;
    el.style.top = `${placed.top}px`;
    el.dataset.side = placed.origin.startsWith('top') ? 'below' : 'above';
  }, [tip]);

  // 一直挂着：收起时淡出，下一次换上新的字
  return createPortal(
    <div ref={box} className="tooltip" role="tooltip" data-on={(on && !!tip) || undefined} aria-hidden={!on}>
      {tip?.text}
      {tip?.key && <kbd className="tooltip-key">{tip.key}</kbd>}
    </div>,
    document.body,
  );
}
