// 放大看的几种动法（图片页第 01 张）：长大、缩回、让开、进来、到头顶一下。快慢和曲线全用令牌。
// 位置都照放图的那一层（和 .stage 一样大）的左上角量：侧栏一收一放它跟着走，图不会飞偏。
// 中途打断从眼前看得见的位置接着走（seen）。减少动态效果时只淡入淡出。
import { reducedMotion, tokenMs, tokenPx, tokenText } from '../../parts';
import type { Rect } from '../../long-list';

export interface Place extends Rect {
  /** 圆角 */
  r: number;
  /** 图在底里的位置（很小的图） */
  inner?: Rect;
}

export interface Parts {
  /** 整块 */
  box: HTMLElement;
  /** 块里露出图的那一截（长图在这里面滚） */
  view: HTMLElement;
}

const px = (n: number) => `${n}px`;
const at = (b: Rect) => `translate(${b.x}px, ${b.y}px)`;
export const boxStyle = (b: Rect) => ({ transform: at(b), width: px(b.w), height: px(b.h) });
export const viewStyle = (inner: Rect | undefined) =>
  inner && { inset: 'auto', left: px(inner.x), top: px(inner.y), width: px(inner.w), height: px(inner.h) };
const whole = (b: Rect): Rect => ({ x: 0, y: 0, w: b.w, h: b.h });

export const relative = (rect: DOMRect, to: DOMRect): Rect => ({ x: rect.left - to.left, y: rect.top - to.top, w: rect.width, h: rect.height });

/** 眼前看得见的位置 */
export function seen({ box, view }: Parts, layer: HTMLElement): Place {
  const now = box.getBoundingClientRect();
  const inner = relative(view.getBoundingClientRect(), now);
  const full = inner.x === 0 && inner.y === 0 && inner.w === now.width && inner.h === now.height;
  return { ...relative(now, layer.getBoundingClientRect()), r: parseFloat(getComputedStyle(box).borderTopLeftRadius) || 0, ...(full ? {} : { inner }) };
}

export const stop = ({ box, view }: Parts) => [box, view].forEach((el) => el.getAnimations().forEach((run) => run.cancel()));
export const flying = ({ box }: Parts) => box.getAnimations().some((run) => run.playState === 'running');

/** 从 from 走到 to；stay：走完停在 to（缩回墙上的，接着就拿掉了） */
export function fly(parts: Parts, from: Place, to: Place, stay = false): Promise<void> {
  stop(parts);
  const how = { duration: tokenMs('--t-layout'), easing: tokenText('--ease-layout'), fill: stay ? ('forwards' as const) : ('none' as const) };
  if (reducedMotion()) return fade(parts, stay ? 0 : 1);
  const run = parts.box.animate([{ ...boxStyle(from), borderRadius: px(from.r) }, { ...boxStyle(to), borderRadius: px(to.r) }], how);
  if (from.inner || to.inner) {
    const step = (inner: Rect) => ({ left: px(inner.x), top: px(inner.y), width: px(inner.w), height: px(inner.h) });
    parts.view.animate([step(from.inner ?? whole(from)), step(to.inner ?? whole(to))], how);
  }
  return done(run);
}

/** 原地淡入（1）、淡出（0） */
export function fade({ box }: Parts, to: 0 | 1): Promise<void> {
  return done(box.animate([{ opacity: 1 - to }, { opacity: to }], {
    duration: tokenMs('--t-swap'), easing: tokenText('--ease-out'), fill: to ? 'none' : 'forwards',
  }));
}

/** 换张时新的一张从翻的那一边滑进来一点 */
export function comeIn({ box }: Parts, to: Rect, dir: 1 | -1) {
  if (reducedMotion()) return void box.animate([{ opacity: 0 }, { opacity: 1 }], tokenMs('--t-swap'));
  const from = { ...to, x: to.x + dir * tokenPx('--sp-24') };
  box.animate([{ opacity: 0, transform: at(from) }, { opacity: 1, transform: at(to) }], { duration: tokenMs('--t-control'), easing: tokenText('--ease-out') });
}

/** 旧的一张往另一边让开、淡掉：从眼下的样子起 */
export function makeWay(parts: Parts, layer: HTMLElement, dir: 1 | -1): Promise<void> {
  const from = seen(parts, layer);
  const opacity = getComputedStyle(parts.box).opacity;
  stop(parts);
  const to = reducedMotion() ? from : { ...from, x: from.x - dir * tokenPx('--sp-12') };
  return done(
    parts.box.animate([{ ...boxStyle(from), opacity }, { ...boxStyle(to), opacity: 0 }], {
      duration: tokenMs('--t-fast'),
      easing: tokenText('--ease-out'),
      fill: 'forwards',
    }),
  );
}

/** 到头了：往要翻的那边顶一下又回来 */
export function bump(box: HTMLElement, dir: 1 | -1) {
  if (reducedMotion() || box.getAnimations().length > 0) return;
  const rest = box.style.transform;
  const push = `${rest} translateX(${-dir * tokenPx('--sp-8')}px)`;
  box.animate([{ transform: `${rest} translateX(0)` }, { transform: push, offset: 0.35 }, { transform: `${rest} translateX(0)` }], {
    duration: tokenMs('--t-control'),
    easing: tokenText('--ease-out'),
  });
}

/** 放完算完；半路被换掉的永远不算 */
const done = (run: Animation) => new Promise<void>((ok) => run.finished.then(() => ok(), () => undefined));
