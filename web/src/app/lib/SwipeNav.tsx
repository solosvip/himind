// 触控板两指横划（DESIGN.md「交互」，照新原型 行为.js 的 swipeNav）：往右划返回、往左划前进（和浏览器一样），整扇窗口都能划。
// 划的时候窗口边上冒出一个圆形箭头跟着手指走，划够了变实心、马上跳（浏览器里看不出手指什么时候离开，等惯性停下要多等半秒以上）；
// 没划够就缩回去。手指下面的东西自己能左右滚时先让它滚、滚到头才算；标了 data-swipe="own" 的（以后的看图翻页）自己接；
// 菜单、确认框开着时不算；竖着滚为主的不算；按着 ⌃ 的是双指缩放。
// 「一次」怎么切（手指加惯性合成一次、结束后冷却）用 shared 里共用的那一份，这里只写窗口返回的手感。
// 箭头的位置、样子直接改 DOM（每秒六十下，不经 React 重画）。
import { useEffect, useRef } from 'react';
import { Icon } from '../../icons';
import { layerOpen, tokenMs } from '../../parts';
import { oneSwipe } from '../../shared';

type Dir = 'back' | 'forward';

/** 划多远算数 */
const FULL = 140;
/** 窗口返回的手感：惯性里不另算一划（误触一次会退整页）；手停稳后再缓 300ms，免得惯性的尾巴又起一划 */
const WINDOW_SWIPE = { restartDuringMomentum: false, cooldownAfterEnd: 300 } as const;

/** 手指底下有没有东西还能往这边横着滚 */
function scrollsX(target: EventTarget | null, dx: number): boolean {
  for (let el = target instanceof Element ? target : null; el && el !== document.body; el = el.parentElement) {
    if (!/(auto|scroll)/.test(getComputedStyle(el).overflowX) || el.scrollWidth <= el.clientWidth + 1) continue;
    if (dx < 0 ? el.scrollLeft > 0 : el.scrollLeft + el.clientWidth < el.scrollWidth - 1) return true;
  }
  return false;
}

export function SwipeNav({ can, go }: { can(dir: Dir): boolean; go(dir: Dir): void }) {
  const tip = useRef<HTMLDivElement>(null);
  const latest = useRef({ can, go });
  latest.current = { can, go };

  useEffect(() => {
    const el = tip.current;
    if (!el) return;
    const retract = () => {
      delete el.dataset.on;
      el.style.setProperty('--p', '0');
    };
    let timer = 0;
    const swipe = oneSwipe<{ dir: Dir; x: number; went: boolean }>({
      ...WINDOW_SWIPE,
      beginGesture: (e) => {
        if (Math.abs(e.deltaX) <= Math.abs(e.deltaY) * 1.3 || Math.abs(e.deltaX) < 2) return null;
        const own = e.target instanceof Element && e.target.closest('[data-swipe="own"]');
        if (own || layerOpen() || scrollsX(e.target, e.deltaX)) return null;
        const dir: Dir = e.deltaX < 0 ? 'back' : 'forward';
        return latest.current.can(dir) ? { dir, x: 0, went: false } : null;
      },
      onStart: (cur) => {
        clearTimeout(timer);
        delete el.dataset.armed;
        el.dataset.dir = cur.dir;
        el.dataset.on = '';
      },
      onWheel: (cur, e) => {
        e.preventDefault();
        if (cur.went) return;
        cur.x = Math.max(0, cur.x + (cur.dir === 'back' ? -e.deltaX : e.deltaX));
        el.style.setProperty('--p', String(Math.min(1, cur.x / FULL)));
        if (cur.x < FULL) return;
        cur.went = true;
        el.dataset.armed = '';
        latest.current.go(cur.dir);
        // 实心的箭头停一下（悬停那么久）再收回
        timer = window.setTimeout(retract, tokenMs('--t-fast'));
      },
      onEnd: (cur) => {
        if (!cur.went) retract();
      },
    });
    const wheel = (e: WheelEvent) => {
      if (!e.defaultPrevented && !e.ctrlKey) swipe(e);
    };
    window.addEventListener('wheel', wheel, { passive: false });
    return () => {
      window.removeEventListener('wheel', wheel);
      clearTimeout(timer);
    };
  }, []);

  return (
    <div ref={tip} className="swipe-nav" aria-hidden="true">
      <span className="swipe-nav-back">
        <Icon name="back" size="lg" />
      </span>
      <span className="swipe-nav-forward">
        <Icon name="forward" size="lg" />
      </span>
    </div>
  );
}
