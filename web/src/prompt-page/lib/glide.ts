// 墙重排以后（搜、筛、变宽变窄、来了新的），留下的那几格从屏幕上原来的地方滑到新的地方，新来的原地淡进来；原来不在眼前的不飞过来。
import { reducedMotion, tokenMs, tokenText } from '../../parts';
import type { Box } from './mosaic';

const NAME = 'prompt-glide';
/** 新来的等滑的走开一点再淡进来 */
const ENTER = { duration: 180, delay: 120, fill: 'backwards' as const };

/** 正滑着的，接着眼前看得见的地方滑 */
function nowAt(el: HTMLElement): DOMMatrix {
  const running = el.getAnimations().filter((one) => one.id === NAME);
  const at = running.length ? new DOMMatrix(getComputedStyle(el).transform) : new DOMMatrix();
  for (const one of running) one.cancel();
  return at;
}

/** from、to 都从滚动区的左上角算；from 是 null 的是新来的。grow：大小也跟着变（画面），不然只挪（字） */
export function glide(el: HTMLElement, from: Box | null, to: Box, grow = true) {
  if (reducedMotion()) return;
  if (!from) return void (el.animate([{ opacity: 0 }, { opacity: 1 }], ENTER).id = NAME);
  const m = nowAt(el), x = from.x + m.e - to.x, y = from.y + m.f - to.y, [w, h] = grow ? [(from.w * m.a) / to.w, (from.h * m.d) / to.h] : [1, 1];
  if (Math.abs(x) < 0.5 && Math.abs(y) < 0.5 && Math.abs(w - 1) < 0.002 && Math.abs(h - 1) < 0.002) return;
  const start = { transform: `translate(${x}px, ${y}px) scale(${w}, ${h})`, transformOrigin: '0 0' };
  el.animate([start, { transform: 'none', transformOrigin: '0 0' }], { duration: tokenMs('--t-layout'), easing: tokenText('--ease-layout') }).id = NAME;
}
