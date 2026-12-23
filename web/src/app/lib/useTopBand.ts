// 窗口最上面那一条（docs/adr/0009）：外框把系统的红绿灯摆到网页说的位置，最上面那一条的空白处由外框接着拖窗口。
// 网页告诉外框：红绿灯第一颗的圆心在哪（和工具栏那一条的中线对齐），那一条里哪些地方是按钮、输入框（这些让给网页，点了照常是点）。
// 按钮挪了、出现了、藏了（侧栏收起、浮出，详情开关，窗口变大小）都重报一次；一帧最多报一次，和上次一样就不报。
import { useEffect } from 'react';
import type { Rect, Shell } from '../../bridge';
import { tokenPx } from '../../parts';

// data-band-control：不是按钮、但按住也要让给网页的（列表和详情之间的分隔线）
const CONTROLS = 'button, input, select, textarea, a[href], [role="button"], [contenteditable="true"], [contenteditable=""], [data-band-control]';
// 滚动区里的东西滚到工具栏那一条底下时，是隔着毛玻璃看见的内容，那一截照样是拖窗口的地方（和 Mac 自带的应用一样），不报
const SCROLLED = '.scroller';
// 这些地方变了不影响按钮的位置，不用重新找：滚动区里的内容、工具栏后面那层玻璃（滚动时每一帧改透明度）、两指横划的箭头（每一下都改位置）
const QUIET = '.scroller, .edge, .swipe-nav';

export function useTopBand(shell: Shell) {
  useEffect(() => {
    const barTop = tokenPx('--win-inset') + tokenPx('--block-inset');
    shell.placeTraffic(tokenPx('--traffic-x'), barTop + tokenPx('--tb-band') / 2);

    let queued = false;
    let last = '';
    const report = () => {
      if (queued) return;
      queued = true;
      requestAnimationFrame(() => {
        queued = false;
        const rects = controlsInBand(barTop + tokenPx('--tb-band'));
        const text = JSON.stringify(rects);
        if (text === last) return;
        last = text;
        shell.reportControls(rects);
      });
    };
    const watch = new MutationObserver((records) => {
      if (records.some((r) => !(r.target instanceof Element && r.target.closest(QUIET)))) report();
    });
    watch.observe(document.body, { subtree: true, childList: true, attributes: true });
    window.addEventListener('resize', report);
    // 侧栏滑出滑进、详情推进来的动画放完时，按钮才停在最后的位置
    document.addEventListener('transitionend', report, true);
    document.addEventListener('animationend', report, true);
    report();
    return () => {
      watch.disconnect();
      window.removeEventListener('resize', report);
      document.removeEventListener('transitionend', report, true);
      document.removeEventListener('animationend', report, true);
    };
  }, [shell]);
}

/** 顶上 band 那么高里看得见、点得到的按钮们（网页坐标，取整） */
function controlsInBand(band: number): Rect[] {
  const rects: Rect[] = [];
  for (const el of document.querySelectorAll<HTMLElement>(CONTROLS)) {
    const r = el.getBoundingClientRect();
    // inert 的（看大图开着时后面的整个界面）点不到，也不报：那里照样是拖窗口
    if (!r.width || !r.height || r.top >= band || el.closest(SCROLLED) || el.closest('[inert]')) continue;
    const style = getComputedStyle(el);
    if (style.visibility === 'hidden' || style.pointerEvents === 'none') continue;
    rects.push({ x: Math.round(r.left), y: Math.round(r.top), w: Math.round(r.width), h: Math.round(r.height) });
  }
  return rects;
}
