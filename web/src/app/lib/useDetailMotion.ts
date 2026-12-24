// 详情的进出（DESIGN.md「动效」「交互」）：在列表里点开一条，详情从右边推进来（盖上来的那种整块从右边滑入）；
// 到一个页面时详情直接摆好、只淡入（比如回到一个离开时开着详情的列表）；关上时淡出，盖着的那种往右滑出去、列表工具栏同时淡回来。
// 关上的那一下内容还留着，动画放完才拿掉。减少动态效果时都只淡入淡出（parts 的 animate）。
// 进列表自动打开第一条（place）也算「到一个页面时」：直接摆好、只淡入，列表一下到最终的宽度，不从宽慢慢变窄。
// 开着时换一条（键盘上下、点列表里别的一条，swap）：旧的往一边淡出、新的从另一边淡入（照新原型 动效.js 的 swap）。
import { useEffect, useLayoutEffect, useReducer, useRef, useState } from 'react';
import { animate, tokenMs, tokenPx, tokenText } from '../../parts';
import type { Layout } from './layout';

/** wall：这一页是图片墙，开着的那张画在 photo-detail 那一层 */
export function useDetailMotion<T extends { id: number }>(mode: Layout['mode'], item: T | null, page: string, wall: boolean) {
  const pane = useRef<HTMLElement>(null);
  const inner = useRef<HTMLDivElement>(null);
  const [uncovering, setUncovering] = useState(false);
  // 下一次打开是直接摆好的（place 说的）：这一帧列表不带宽度动画
  const [placing, setPlacing] = useState(false);
  const placed = useRef(false);
  // 换一条时新的从哪边来：1 下面、-1 上面、0 原地淡入；null 是没在换
  const swapping = useRef<number | null>(null);

  // 关上以后内容先留着，等淡出放完
  const last = useRef<{ item: T; page: string; wall: boolean } | null>(null);
  if (item) last.current = { item, page, wall };
  const [, redraw] = useReducer((n: number) => n + 1, 0);
  useEffect(() => {
    if (item) return;
    const timer = window.setTimeout(() => {
      last.current = null;
      redraw();
      // 多等的 80ms 是保险（放完的那一帧可能晚一点到），不是动效的数
    }, tokenMs('--t-layout') + 80);
    return () => clearTimeout(timer);
  }, [item]);

  const before = useRef({ mode, page });
  useLayoutEffect(() => {
    const was = before.current;
    before.current = { mode, page };
    // 图片墙上点开的一张：长大、缩回是图自己的事（photo-detail），工具栏和底下那一条的进出写在 photoPane.css
    if (was.mode === mode || mode === 'photo' || was.mode === 'photo') return;
    const arrived = placed.current;
    placed.current = false;
    const timing = { duration: tokenMs('--t-layout'), easing: tokenText('--ease-layout') };
    const [box, body] = [pane.current, inner.current];
    if (!box || !body) return;
    if (was.mode === 'none' && (was.page !== page || arrived)) animate(body, [{ opacity: 0 }, { opacity: 1 }], { duration: tokenMs('--t-swap'), easing: tokenText('--ease-out') });
    else if (was.mode === 'none' && mode === 'overlay') animate(box, [{ transform: 'translateX(100%)' }, { transform: 'none' }], timing);
    else if (was.mode === 'none') animate(body, [{ opacity: 0, transform: `translateX(${tokenPx('--sp-24')}px)` }, { opacity: 1, transform: 'none' }], { ...timing, delay: tokenMs('--t-stagger'), fill: 'backwards' });
    else if (mode === 'none' && was.mode === 'split') animate(body, [{ opacity: 1 }, { opacity: 0, transform: `translateX(${tokenPx('--sp-16')}px)` }], timing);
  }, [mode, page]);

  // 进出图片墙时上一页那条不留（一边是大图、一边是分栏，留着会冒出另一边的工具栏）。别的来源留着：搜索换一个词，
  // 结果还没回来的那一下详情拆掉重搭，原版要重新装一遍
  const kept = last.current;
  const shown = item ?? (kept && (kept.page === page || (!kept.wall && !wall)) ? kept.item : null);
  const shownId = shown?.id ?? null;
  // 换上的那一条从 swap 说的那边淡入；只动内容，工具栏不动
  useLayoutEffect(() => {
    const dir = swapping.current;
    swapping.current = null;
    const fresh = inner.current?.querySelector<HTMLElement>(':scope > .detail-body:not(.detail-ghost) > .scroller');
    if (dir === null || !fresh) return;
    const dy = dir * tokenPx('--sp-12');
    animate(fresh, [{ opacity: 0, transform: `translateY(${dy}px)` }, { opacity: 1, transform: 'none' }], { duration: tokenMs('--t-swap'), easing: tokenText('--ease-out') });
  }, [shownId]);

  /** 接下来要打开的是进列表时自动开的：直接摆好、只淡入 */
  const place = () => {
    placed.current = true;
    setPlacing(true);
    requestAnimationFrame(() => requestAnimationFrame(() => setPlacing(false)));
  };

  /** 开着时要换成另一条（换之前叫）：dir 1 是往下换（新的从下面来）、-1 往上、0 不知道先后（原地淡入）。
   *  旧的那份照页面上的样子拷一份（拿掉工具栏）盖在原处淡出、放完拿掉：React 换上新的时旧的已经没了。一路按着换，上一份马上拿掉 */
  const swap = (dir: number) => {
    const box = inner.current;
    const old = box?.querySelector<HTMLElement>(':scope > .detail-body:not(.detail-ghost)');
    const oldScroller = old?.querySelector<HTMLElement>(':scope > .scroller');
    if (!box || !old || !oldScroller || mode === 'none' || mode === 'photo') return;
    for (const ghost of box.querySelectorAll(':scope > .detail-ghost')) ghost.remove();
    const ghost = old.cloneNode(true) as HTMLElement;
    ghost.classList.add('detail-ghost');
    ghost.inert = true;
    ghost.setAttribute('aria-hidden', 'true');
    for (const bar of ghost.querySelectorAll(':scope > .tb, :scope > .edge')) bar.remove();
    box.append(ghost);
    const copy = ghost.querySelector<HTMLElement>(':scope > .scroller');
    if (copy) copy.scrollTop = oldScroller.scrollTop;
    // 上一条还在淡入时又换了：从它眼下的样子接着淡出，不先闪成全亮
    const seen = Number(getComputedStyle(oldScroller).opacity);
    const from = Number.isFinite(seen) ? seen : 1;
    const dy = Math.sign(dir) * tokenPx('--sp-12');
    const out = animate(copy ?? ghost, [{ opacity: from, transform: 'none' }, { opacity: 0, transform: `translateY(${-dy}px)` }], { duration: tokenMs('--t-swap'), easing: tokenText('--ease-out'), fill: 'forwards' });
    void out.finished.finally(() => ghost.remove());
    swapping.current = Math.sign(dir);
  };

  /** 关上详情：盖着的那种先往右滑出去，再交给 done（换地址、换布局） */
  const close = (done: () => void) => {
    const el = pane.current;
    if (mode !== 'overlay' || !el) return done();
    setUncovering(true);
    const out = animate(el, [{ transform: 'none' }, { transform: 'translateX(100%)' }], { duration: tokenMs('--t-control'), easing: tokenText('--ease-out'), fill: 'forwards' });
    void out.finished.then(() => {
      done();
      requestAnimationFrame(() => {
        out.cancel();
        setUncovering(false);
      });
    });
  };

  return { pane, inner, shown, uncovering, placing, close, place, swap };
}
