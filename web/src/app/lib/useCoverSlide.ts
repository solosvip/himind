// 拖窗口跨过「两栏 ⇄ 一栏」的分界（DESIGN.md「布局」，照新原型 外壳.js 的 slideCover）：
// 详情先原地变成盖在上面的样子，再把左边缘滑过去盖住列表、或退回去露出列表；拖到一半又拖回去，就从当时的位置往回滑。
// 滑的这段时间列表保持原来的宽度，不在详情底下重新折行；滑完再一下换好，不带动画。
// 这里直接改 .win 和详情那一栏的 DOM（data-cover、--held-list-w、--cover 的动画），不经 React 重画：
// 要赶在浏览器第一次算新样式之前摆好，列表的宽度才不会先动起来。
// data-cover：slide 是正在滑；settle 是刚滑完，列表换宽度的这一两帧不带动画。
// 减少动态效果时不滑（DESIGN.md「动效」）：直接换成新的样子，盖上来的那一下详情淡入。
import { useLayoutEffect, useRef, type RefObject } from 'react';
import { animate, reducedMotion, tokenMs, tokenPx, tokenText } from '../../parts';
import type { Layout } from './layout';

export function useCoverSlide(win: RefObject<HTMLElement | null>, pane: RefObject<HTMLElement | null>, mode: Layout['mode'], list: number | null) {
  const before = useRef({ mode, list });
  const run = useRef<Animation | null>(null);

  useLayoutEffect(() => {
    const was = before.current;
    before.current = { mode, list };
    const w = win.current;
    const el = pane.current;
    if (!w || !el || was.mode === mode) return;
    const covering = was.mode === 'split' && mode === 'overlay';
    const uncovering = was.mode === 'overlay' && mode === 'split';
    if (!covering && !uncovering) return stop(w, run);
    if (reducedMotion()) {
      stop(w, run);
      if (covering) animate(el, [{ opacity: 0 }, { opacity: 1 }], { duration: tokenMs('--t-layout'), easing: tokenText('--ease-out') });
      return;
    }

    // 详情一栏的左边缘离这一栏的左边多远：盖着时在窗口最左边（这一栏离窗口边 win-inset），两栏时在列表和分隔线后面
    const gap = tokenPx('--block-inset');
    const over = -tokenPx('--win-inset');
    const splitLeft = (width: number | null) => gap + (width ?? 0) + gap;
    const sliding = run.current !== null;
    // 先摆好再量：列表先拿住原来的宽度（变成一栏时）或直接换成新宽度（变回两栏时，它在详情底下）
    if (covering && !sliding) w.style.setProperty('--held-list-w', `${was.list}px`);
    if (uncovering) w.style.removeProperty('--held-list-w');
    w.dataset.cover = 'slide';
    const from = sliding ? parseFloat(getComputedStyle(el).getPropertyValue('--cover')) : covering ? splitLeft(was.list) : over;
    const to = covering ? over : splitLeft(list);
    run.current?.cancel();
    const anim = el.animate([{ '--cover': `${from}px` }, { '--cover': `${to}px` }], {
      duration: tokenMs('--t-layout'),
      easing: tokenText('--ease-layout'),
      fill: 'forwards',
    });
    run.current = anim;
    anim.onfinish = () => {
      if (run.current === anim) stop(w, run);
    };
  }, [mode, list]);
}

/** 滑完（或半路改成没有详情、铺满）：拿掉盖着的样子，列表换宽度的这一两帧不带动画 */
function stop(w: HTMLElement, run: { current: Animation | null }) {
  const anim = run.current;
  if (!anim) return;
  run.current = null;
  w.style.removeProperty('--held-list-w');
  w.dataset.cover = 'settle';
  anim.cancel();
  requestAnimationFrame(() =>
    requestAnimationFrame(() => {
      if (!run.current) delete w.dataset.cover;
    }),
  );
}
