// 名单里少了几张、多了几张，画面上怎么换（卡片墙写了 moves 的那几面：选题标成写过了、取消一颗星、撤销回来）：
// 留下的滑到新位置（CardWall 的 slide），走的在原处淡出，新来的等它们让开了再淡进来。减少动态效果时直接换。
// 走的那张 React 已经拿掉了：照它原样复一份摆在原处，画完就扔，点不到、读屏软件不念。
import { reducedMotion, tokenMs, tokenText } from '../../parts';

/** 换之前画着哪几张；焦点在哪一张的第几个能按的上 */
export interface Before {
  drawn: ReadonlyMap<string, HTMLElement>;
  focus: { key: string; nth: number } | null;
}

const CAN_FOCUS = 'button, a[href], input, textarea';
const keyOf = (el: Element) => (el as HTMLElement).dataset.cardKey;

/** 要在 React 换上新的以前叫 */
export function lookBefore(list: HTMLElement): Before {
  const drawn = new Map([...list.children].flatMap((el) => (keyOf(el) ? [[keyOf(el)!, el as HTMLElement] as const] : [])));
  const active = document.activeElement;
  const card = active && list.contains(active) ? active.closest<HTMLElement>('[data-card-key]') : null;
  return { drawn, focus: card ? { key: keyOf(card)!, nth: [...card.querySelectorAll(CAN_FOCUS)].indexOf(active!) } : null };
}

/** was、now：换之前、换之后每一张排第几；shift：换的时候滚动条挪了多少 */
export function crossOver(list: HTMLElement, before: Before, was: ReadonlyMap<string, number>, now: ReadonlyMap<string, number>, shift: number): void {
  if (before.focus && !now.has(before.focus.key)) handOver(list, before.focus, was, now);
  if (reducedMotion()) return;
  for (const [key, el] of before.drawn) if (!now.has(key)) leave(list, el, shift);
  for (const el of list.children) if (keyOf(el) && !before.drawn.has(keyOf(el)!)) arrive(el);
}

function leave(list: HTMLElement, el: HTMLElement, shift: number): void {
  const ghost = el.cloneNode(true) as HTMLElement;
  delete ghost.dataset.cardKey;
  ghost.dataset.leaving = '';
  ghost.inert = true;
  ghost.setAttribute('aria-hidden', 'true');
  list.append(ghost);
  const stay = `translateY(${shift}px)`;
  const timing: KeyframeAnimationOptions = { duration: tokenMs('--t-fast'), easing: tokenText('--ease-out'), fill: 'forwards' };
  const run = ghost.animate([{ opacity: 1, transform: stay }, { opacity: 0, transform: stay }], timing);
  const drop = () => ghost.remove();
  run.finished.then(drop, drop);
}

function arrive(el: Element): void {
  el.animate([{ opacity: 0 }, { opacity: 1 }], { duration: tokenMs('--t-swap'), delay: tokenMs('--t-fast'), easing: 'ease', fill: 'backwards' });
}

/** 焦点原来在走的那张里：挪到补上来那一张的同一颗按钮上（走的是最后一张就挪到前一张），接着按键盘不用从头走 */
function handOver(list: HTMLElement, focus: { key: string; nth: number }, was: ReadonlyMap<string, number>, now: ReadonlyMap<string, number>): void {
  if (document.activeElement && document.activeElement !== document.body) return;
  const at = was.get(focus.key) ?? 0;
  const stayed = [...list.children].filter((el) => keyOf(el) && was.has(keyOf(el)!) && now.has(keyOf(el)!));
  const next = stayed.find((el) => was.get(keyOf(el)!)! > at) ?? stayed.at(-1);
  next?.querySelectorAll<HTMLElement>(CAN_FOCUS)[focus.nth]?.focus({ preventScroll: true });
}
