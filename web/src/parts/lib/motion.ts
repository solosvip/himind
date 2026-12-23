// 页面里用 .animate() 写的动画都经这里（DESIGN.md「动效」，照新原型 动效.js 的 animate）：
// 系统开了「减少动态效果」时，位移、缩放一律换成淡入淡出——从别处来的淡入，往别处去的淡出，只变透明度。
// 时长照旧从令牌读（tokenMs，减少动态效果时整体变快）。写在 CSS 里的动画在各自的样式里另写一份（@media prefers-reduced-motion）。

import { tokenMs, tokenText } from './cssToken';

export const reducedMotion = () => typeof matchMedia === 'function' && matchMedia('(prefers-reduced-motion: reduce)').matches;

/** 减少动态效果时的那一份：只留头尾两帧的透明度；没写透明度的，头一帧不在原位（从别处来）算 0，末一帧不在原位（往别处去）算 0 */
export function fadeOnly(frames: Keyframe[]): Keyframe[] {
  const opacity = (frame: Keyframe | undefined) => {
    if (frame?.opacity !== undefined && frame.opacity !== null) return Number(frame.opacity);
    const moved = frame?.transform !== undefined && frame.transform !== 'none';
    return moved ? 0 : 1;
  };
  return [{ opacity: opacity(frames[0]) }, { opacity: opacity(frames[frames.length - 1]) }];
}

export function animate(el: Element, frames: Keyframe[], timing: KeyframeAnimationOptions): Animation {
  return el.animate(reducedMotion() ? fadeOnly(frames) : frames, timing);
}

/** 庆祝（DESIGN.md「动效」）：标星、放进分类、拖进分类落下时，那颗按钮、那一行的图标轻轻弹一下 */
export function celebrate(el: Element | null | undefined): void {
  if (!el) return;
  animate(el, [{ transform: 'scale(1)' }, { transform: 'scale(1.28)', offset: 0.4 }, { transform: 'scale(.96)', offset: 0.7 }, { transform: 'scale(1)' }], {
    duration: tokenMs('--t-celebrate'),
    easing: tokenText('--ease-out'),
  });
}

/** 飞过去：钉在窗口上的 el 从它现在的位置飞到 target 那一块的正中、缩小淡掉（拖放松手时卡片飞进分类、取消时飞回原处） */
export function flyTo(el: HTMLElement, target: DOMRect, { scaleTo = 0.3 }: { scaleTo?: number } = {}): Promise<void> {
  const from = el.getBoundingClientRect();
  const dx = target.left + target.width / 2 - (from.left + from.width / 2);
  const dy = target.top + target.height / 2 - (from.top + from.height / 2);
  const now = getComputedStyle(el).transform;
  const base = now === 'none' ? '' : now;
  const run = animate(el, [{ transform: base || 'none', opacity: 1 }, { transform: `translate(${dx}px, ${dy}px) ${base} scale(${scaleTo})`, opacity: 0 }], {
    duration: tokenMs('--t-control'),
    easing: tokenText('--ease-layout'),
    fill: 'forwards',
  });
  return run.finished.then(
    () => undefined,
    () => undefined,
  );
}
