// 菜单、小面板什么时候自己收起（两样同一套）：点了外面、打开它的那一处挪了、窗口真的变了大小、窗口失去焦点（stays 的不收）。
// 外面滚动了不一定收：只有跟着滚走的才收。别处自己滚一下（换了一页，左栏把现在这一行滚到看得见）不收，不然菜单一闪就没（待定第 246 张）。
import { useEffect, useRef } from 'react';
import { closeFloat } from './floatStore';

interface Shut {
  /** 正在淡出：不听了 */
  leaving: boolean;
  /** 打开它的按钮：点它是按钮自己收（openMenu、openPanel 认得同一颗）；右键菜单没有 */
  opener: Element | null;
  /** 贴着谁：按钮，或右键点的那一处 */
  anchor: Element | null;
  /** 点的、滚的这一处在不在它里面 */
  inside: (node: Node) => boolean;
  /** 窗口失去焦点时不收：要去别的软件里拷贝东西再回来贴的 */
  stays?: boolean;
}

export function useShut({ leaving, opener, anchor, inside, stays }: Shut): void {
  const holds = useRef(inside);
  holds.current = inside;
  useEffect(() => {
    if (leaving) return;
    const within = (target: EventTarget | null) => target instanceof Node && holds.current(target);
    const down = (event: PointerEvent) => {
      if (within(event.target) || (event.target instanceof Node && opener?.contains(event.target))) return;
      closeFloat();
    };
    const from = anchor?.getBoundingClientRect();
    const scroll = (event: Event) => {
      if (within(event.target)) return;
      const now = anchor?.isConnected ? anchor.getBoundingClientRect() : null;
      if (!from || !now || Math.abs(now.top - from.top) > 1 || Math.abs(now.left - from.left) > 1) closeFloat();
    };
    const [width, height] = [window.innerWidth, window.innerHeight];
    const resize = () => {
      if (window.innerWidth !== width || window.innerHeight !== height) closeFloat({ instant: true });
    };
    const blur = () => closeFloat({ instant: true });
    document.addEventListener('pointerdown', down, true);
    document.addEventListener('scroll', scroll, true);
    window.addEventListener('resize', resize);
    if (!stays) window.addEventListener('blur', blur);
    return () => {
      document.removeEventListener('pointerdown', down, true);
      document.removeEventListener('scroll', scroll, true);
      window.removeEventListener('resize', resize);
      window.removeEventListener('blur', blur);
    };
  }, [leaving, opener, anchor, stays]);
}
