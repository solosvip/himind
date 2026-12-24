// 外面那一栏正滑着时，滑完有多宽：卡片墙照它一次排好，和那一栏、和侧栏一起滑，不等它停下来再动。
import { reducedMotion } from '../../parts';

/** 外面正滑着变宽变窄（列表那一栏跟着详情开关，旁边的侧栏滑进滑出，或者两样一起）：滑完以后 self 有多宽、什么时候滑完；没有在滑的是 null。
 *  正变着的宽带小数：照不取整的算，不然每一帧算出来差零点几，卡片墙来回重排、重滑 */
export function endWidth(self: HTMLElement): { to: number; done: Promise<unknown> } | null {
  let to = self.getBoundingClientRect().width;
  let done: Promise<unknown> | null = null;
  for (let el = self; el !== document.body && el.parentElement; el = el.parentElement) {
    const parent = el.parentElement;
    const own = moving(el, 'width');
    if (own) {
      to += own.end - parseFloat(getComputedStyle(el).width);
      done = own.done;
    }
    // 占着旁边剩下的全部（侧栏右边那一块）：旁边让出、占回多少，它就宽窄多少
    const rest = getComputedStyle(el).flexGrow !== '0';
    // 这一层自己定了宽、不跟着外面（开着详情时的列表）：外面再变也变不到它
    if (own ? !own.fluid : !rest && inside(parent) - el.getBoundingClientRect().width > 1) break;
    // 减少动态效果时侧栏是先淡出、再一下让出来的，不跟
    for (const near of rest && !reducedMotion() ? parent.children : []) {
      const side = near === el || !(near instanceof HTMLElement) ? null : moving(near, 'margin-left');
      if (!side) continue;
      to -= side.end - parseFloat(getComputedStyle(near).marginLeft);
      done ??= side.done;
    }
  }
  return done && { to, done };
}

/** 这一层的 what 正在过渡：终点是几像素、是不是跟着外面多宽变（写的百分比）、什么时候走完 */
function moving(el: HTMLElement, what: 'width' | 'margin-left'): { end: number; fluid: boolean; done: Promise<unknown> } | null {
  for (const anim of el.getAnimations()) {
    if (!(anim instanceof CSSTransition) || anim.transitionProperty !== what || anim.playState === 'finished' || anim.playState === 'idle') continue;
    const last = anim.effect instanceof KeyframeEffect ? anim.effect.getKeyframes().at(-1) : undefined;
    const value = String((what === 'width' ? last?.width : last?.marginLeft) ?? '');
    const end = lengthOf(value, el.parentElement);
    if (end !== null) return { end, fluid: value.endsWith('%'), done: anim.finished };
  }
  return null;
}

/** 一层里头放内容的地方多宽（clientWidth 是取整的，把小数补回来；滚动条、边框照旧不算） */
function inside(el: HTMLElement): number {
  const style = getComputedStyle(el);
  return el.clientWidth - el.offsetWidth + el.getBoundingClientRect().width - parseFloat(style.paddingLeft) - parseFloat(style.paddingRight);
}

/** 过渡的终点写的宽：像素照写；百分比照外面那一层放内容的宽算（列表那一栏关上详情时是 100%） */
function lengthOf(value: string, parent: HTMLElement | null): number | null {
  const n = parseFloat(value);
  if (!Number.isFinite(n)) return null;
  if (value.endsWith('px')) return n;
  return value.endsWith('%') && parent ? (inside(parent) * n) / 100 : null;
}
