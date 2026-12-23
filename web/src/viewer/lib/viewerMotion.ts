// 看大图的几下动（照新原型 推特.js 的 viewer，DESIGN.md「动效」）：
// 打开——背后的深色和模糊淡进来，图从点的那张缩略图的位置放大到正中（布局的弹簧）；
// 关掉——深色淡掉，图缩回那张缩略图（缩略图不在了就原地淡掉）；
// 翻一张——新的一张从翻的那一边滑进来一点、淡进来；到头了——图往那边顶一下又回来，不绕回。
// 系统开了「减少动态效果」时 animate 自己换成只变透明度。
import { animate, tokenMs, tokenPx, tokenText } from '../../parts';
import { zoomFrom, type Box, type ViewFromPlace } from './viewerModel';

/** 看得见的那一块；不在页面上了、被藏起来了是 null（给的是一块位置就用它） */
function shownBox(from: ViewFromPlace | null): Box | null {
  if (from === null) return null;
  if (from instanceof HTMLElement && !from.isConnected) return null;
  const box = from instanceof HTMLElement ? from.getBoundingClientRect() : from;
  return box.width && box.height ? box : null;
}

const fade = (from: number, to: number): Keyframe[] => [{ opacity: from }, { opacity: to }];

/** 放大缩回要的：深色底、那张图、四周的按钮、从哪放大出来 */
type Zoom = { dim: HTMLElement; img: HTMLElement | null; chrome: HTMLElement[]; from: ViewFromPlace | null };

export function zoomIn({ dim, img, chrome, from }: Zoom) {
  const timing = { duration: tokenMs('--t-layout'), easing: tokenText('--ease-out') };
  animate(dim, fade(0, 1), timing);
  for (const el of chrome) animate(el, fade(0, 1), timing);
  if (!img) return;
  const start = shownBox(from);
  const end = img.getBoundingClientRect();
  if (start && end.width) animate(img, [{ transform: zoomFrom(start, end) }, { transform: 'none' }], { duration: tokenMs('--t-layout'), easing: tokenText('--ease-layout') });
  else animate(img, [{ opacity: 0, transform: 'scale(.96)' }, { opacity: 1, transform: 'none' }], timing);
}

export async function zoomOut({ dim, img, chrome, from }: Zoom): Promise<void> {
  const timing = { duration: tokenMs('--t-control'), easing: tokenText('--ease-out'), fill: 'forwards' as const };
  const runs = [animate(dim, fade(1, 0), timing), ...chrome.map((el) => animate(el, fade(1, 0), { ...timing, duration: tokenMs('--t-fast') }))];
  if (img) {
    const end = shownBox(from);
    const start = img.getBoundingClientRect();
    runs.push(
      end && start.width
        ? animate(img, [{ transform: 'none' }, { transform: zoomFrom(end, start), opacity: 0.6 }], { ...timing, easing: tokenText('--ease-layout') })
        : animate(img, fade(1, 0), { ...timing, duration: tokenMs('--t-fast') }),
    );
  }
  await Promise.all(runs.map((run) => run.finished.catch(() => undefined)));
}

/** 翻到的那一张从这一边滑进来：往后翻（1）从右边来，往前翻（-1）从左边来 */
export function slideIn(img: HTMLElement, delta: -1 | 1) {
  animate(img, [{ opacity: 0.4, transform: `translateX(${delta * tokenPx('--sp-24')}px)` }, { opacity: 1, transform: 'none' }], {
    duration: tokenMs('--t-control'),
    easing: tokenText('--ease-out'),
  });
}

/** 到头了：往要翻的那边顶一下又回来 */
export function bump(img: HTMLElement, delta: -1 | 1) {
  const shift = -delta * tokenPx('--sp-8');
  animate(img, [{ transform: 'none' }, { transform: `translateX(${shift}px)`, offset: 0.35 }, { transform: 'none' }], {
    duration: tokenMs('--t-control'),
    easing: tokenText('--ease-out'),
  });
}
