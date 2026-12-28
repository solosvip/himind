// 一块收到没有、从没有长出来、换个高。系统设了减少动态效果时只淡（parts 的 animate）。
import { animate, tokenMs, tokenText } from '../../../parts';

const timing = () => ({ duration: tokenMs('--t-control'), easing: tokenText('--ease-out') });

const NONE = { height: '0px', marginTop: '0px', marginBottom: '0px', paddingTop: '0px', paddingBottom: '0px', opacity: 0 };
/** 动着的时候高连内边距一起算，上下多出来的剪掉；左右不剪，指着那一行垫的底比这一块宽 */
const CLIP = { boxSizing: 'border-box', overflowY: 'clip' };

/** 跟着动的几样，没有时、平常时各是什么样 */
function ends(el: HTMLElement): [HTMLElement, Keyframe, Keyframe][] {
  const { marginTop, marginBottom, paddingTop, paddingBottom } = getComputedStyle(el);
  const full = { height: `${el.getBoundingClientRect().height}px`, marginTop, marginBottom, paddingTop, paddingBottom, opacity: 1 };
  const both: [HTMLElement, Keyframe, Keyframe][] = [[el, { ...CLIP, ...NONE }, { ...CLIP, ...full }]];
  // 整节一起收时，节题上面那一截空在这一节的框外面
  const head = el.querySelector<HTMLElement>(':scope > h2');
  if (head) both.push([head, { marginTop: '0px' }, { marginTop: getComputedStyle(head).marginTop }]);
  return both;
}

/** 收到没有，收完停在那儿 */
export const fold = (el: HTMLElement) => ends(el).map(([one, none, full]) => animate(one, [full, none], { ...timing(), fill: 'forwards' }));

export const unfold = (el: HTMLElement) => ends(el).map(([one, none, full]) => animate(one, [none, full], timing()));

/** 收起来的这一块（was 是收以前在哪），开头已经滚到上面看不见了：底边留在原处，鼠标底下那颗按钮、下面的字都不动，上面的落下来 */
export function keepFoot(el: HTMLElement, was: DOMRect): void {
  const view = el.closest<HTMLElement>('.tp-scroll')!;
  if (was.top >= view.getBoundingClientRect().top) return;
  // 收完再多对一两帧
  const until = performance.now() + tokenMs('--t-control') + 40, over = new AbortController();
  // 自己动手滚了就不再拉着
  view.addEventListener('wheel', () => over.abort(), { passive: true, signal: over.signal });
  const hold = () => {
    if (over.signal.aborted) return;
    view.scrollTop += el.getBoundingClientRect().bottom - was.bottom;
    if (performance.now() < until) requestAnimationFrame(hold);
    else over.abort();
  };
  hold();
}

/** 框 box 里 body 这一段露多露少变了：框从 was 那么高接着变到现在这么高 */
export function resize(box: HTMLElement, body: HTMLElement, was: DOMRect): void {
  // 框里别的（底下那颗按钮）当场就是新的样子，差多少都由这一段补上
  const now = body.offsetHeight, rest = box.offsetHeight - now;
  animate(body, [{ height: `${was.height - rest}px`, maxHeight: 'none' }, { height: `${now}px`, maxHeight: 'none' }], timing());
  if (was.height > now + rest) keepFoot(box, was);
}
