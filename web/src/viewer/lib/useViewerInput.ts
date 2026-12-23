// 看大图开着时的键盘和触控板（DESIGN.md「交互」）：
// ← → 翻一张，Esc、空格关掉（焦点在看大图里的按钮上时空格照常是按那颗按钮）；Tab 只在看大图里的几颗按钮之间走。
// 别的键一律不往下交：列表的 J K、S 标星、⌘⌫ 这些不会在看不见的列表上起作用。菜单（存图片那个）开着时键都给菜单。
// 菜单栏里点的、按 ⌘ 键菜单栏接住的（返回、撤销……），外框告诉网页时 ImageViewer 先把看大图关掉。
// 两指横划翻图（和窗口的返回前进共用 shared 的 oneSwipe 切分「一次」）：一次只翻一张，惯性里手指又划一下马上算下一次，
// 手停了不冷却（照新原型 图文.js 的轮播）；到头了这一次也吞掉，绝不漏给窗口去返回前进（看大图标了 data-swipe="own"）。
import { useEffect, useRef, type RefObject } from 'react';
import { layerOpen } from '../../parts';
import { oneSwipe } from '../../shared';

/** 一次划动横着累计划过多少才翻一张（照新原型的轮播） */
const SWIPE_STEP = 60;

const FOCUSABLE = 'button:not(:disabled), [href], [tabindex]:not([tabindex="-1"])';

export function useViewerInput(root: RefObject<HTMLElement | null>, { close, flip }: { close(): void; flip(delta: -1 | 1): void }) {
  const latest = useRef({ close, flip });
  latest.current = { close, flip };

  useEffect(() => {
    const key = (event: KeyboardEvent) => {
      if (layerOpen()) return;
      // 窗口那一级自己发到 window 上的也拦住（同一个目标上后登记的那几个也不叫）
      event.stopImmediatePropagation();
      if (event.metaKey || event.ctrlKey || event.altKey) return;
      const onButton = event.target instanceof Element && event.target.closest('button') !== null;
      if (event.key === 'Escape' || (event.key === ' ' && !onButton)) {
        event.preventDefault();
        latest.current.close();
      } else if (event.key === 'ArrowLeft' || event.key === 'ArrowRight') {
        event.preventDefault();
        latest.current.flip(event.key === 'ArrowLeft' ? -1 : 1);
      } else if (event.key === 'Tab' && root.current) {
        event.preventDefault();
        cycleFocus(root.current, event.shiftKey ? -1 : 1);
      }
    };
    // 抢在窗口那一级（列表的按键、⌘ 快捷键）前面接
    window.addEventListener('keydown', key, true);
    return () => window.removeEventListener('keydown', key, true);
  }, [root]);

  useEffect(() => {
    const el = root.current;
    if (!el) return;
    const swipe = oneSwipe<{ moved: number }>({
      restartDuringMomentum: true,
      cooldownAfterEnd: 0,
      beginGesture: () => ({ moved: 0 }),
      onStart: (cur, _event, restarted) => {
        if (restarted) cur.moved = 0;
      },
      onWheel: (cur, event, mark) => {
        if (mark.used()) return;
        cur.moved += event.deltaX;
        if (Math.abs(cur.moved) < SWIPE_STEP) return;
        latest.current.flip(cur.moved > 0 ? 1 : -1);
        mark.use();
      },
    });
    const wheel = (event: WheelEvent) => {
      // 后面的列表、详情不跟着滚
      event.preventDefault();
      if (Math.abs(event.deltaX) > Math.abs(event.deltaY)) swipe(event);
    };
    el.addEventListener('wheel', wheel, { passive: false });
    return () => el.removeEventListener('wheel', wheel);
  }, [root]);
}

/** Tab 在 root 里的几颗按钮之间转圈；焦点不在它们上面时从头（⇧Tab 从尾）开始 */
function cycleFocus(root: HTMLElement, direction: 1 | -1) {
  const stops = [...root.querySelectorAll<HTMLElement>(FOCUSABLE)];
  if (stops.length === 0) return;
  const at = stops.indexOf(document.activeElement as HTMLElement);
  const next = at < 0 ? (direction > 0 ? 0 : stops.length - 1) : (at + direction + stops.length) % stops.length;
  stops[next]!.focus();
}
