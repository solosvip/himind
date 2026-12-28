// 换一步时，页上原来就有的挪到新的地方，新来的淡进来，旁边那一栏整块换掉。换以前记下各样东西在窗口哪（placesOf），换完照着挪（glide）。
import { animate, reducedMotion, tokenMs, tokenText } from '../../../parts';
import { SETTLE } from '../drawPage';
import { matched, type Thing } from './matched';

/** 会自己挪的几样，外面的在前。套在里面的，减去外面那层已经挪了多少 */
const THINGS = [
  '.tp-src > *', '.tp-src li', '.tp-toc', '.tp-toc li',
  '.tp-art > *', '.tp-twig > *', '.tp-twig button', '.tp-src-below li',
  '.tp-sec > h2', '.tp-part > *', '.tp-sec li', '.tp-tr', '.tp-cell', '.tp-clash > *',
].join(', ');
/** 整块换掉的：右边那一栏和牵过去的线；窄到一栏时，正文里那一块换的是里面的字 */
const ASIDE = '.tp-in > .tp-proof, .tp-art .tp-step, .tp-thread';
/** 一句话的前半截，和绑着叶子的后半截：老段落里新添的，只淡进来，行里的字挪不了 */
const WORDS = '.tp-nb, :not(.tp-nb) > .tp-say';

export interface Place extends Thing {
  left: number;
  top: number;
  bottom: number;
}

const idsIn = (el: HTMLElement) => [el, ...el.querySelectorAll<HTMLElement>('[data-claim]')].flatMap((one) => one.dataset.claim?.split(' ') ?? []);

function placeOf(el: HTMLElement): Place {
  const { left, top, bottom } = el.getBoundingClientRect();
  const beside = el.closest('.tp-toc, .tp-src, .tp-src-below, .tp-twig')?.className ?? '';
  const home = el.closest<HTMLElement>('.tp-sec')?.dataset.facet ?? beside;
  // 来源分几组；题目下面那排，一枝是一种标记，一片叶子写着的那句话在悬停说明里
  const part = el.dataset.group ?? (el.matches('.tp-twig > *') ? el.dataset.mark : '') ?? '';
  const sort = `${el.tagName}.${el.className} ${part} ${home}`;
  return { sort, text: el.title || (el.textContent ?? ''), claims: new Set(idsIn(el)), left, top, bottom };
}

const thingsIn = (page: HTMLElement) => [...page.querySelectorAll<HTMLElement>(THINGS)].filter((el) => el.getClientRects().length > 0);

/** 现在各样东西在窗口哪 */
export const placesOf = (page: HTMLElement): readonly Place[] => thingsIn(page).map(placeOf);

/** 正读着下面的（题目已经滚出去了）：眼前头一样东西停在原来那么高，上面多了、少了几行不带着它走 */
export function holdStill(view: HTMLElement, page: HTMLElement, before: readonly Place[]): void {
  const edge = view.getBoundingClientRect().top;
  if (before.some((one) => one.sort.startsWith('H1') && one.bottom > edge)) return;
  const now = thingsIn(page).filter((el) => el.closest('.tp-art')).map(placeOf), from = matched(before, now);
  const first = from.findIndex((at) => at !== null && before[at]!.top >= edge);
  if (first >= 0) view.scrollTop += now[first]!.top - before[from[first]!]!.top;
}

/** 从 before 挪到现在的位置，交回半路停下用的。系统设了减少动态效果时不动 */
export function glide(page: HTMLElement, before: readonly Place[]): () => void {
  if (reducedMotion()) return () => {};
  const running: Animation[] = [], view = window.innerHeight;
  // 和左边那束线同一条曲线、同时站定：节题和对着它的那片叶子一路齐着走
  const easing = tokenText('--ease-walk'), rise = tokenMs('--t-walk'), slide = rise * SETTLE;
  // 等原来的差不多挪开了再淡进来，不和路过的字叠着
  const late = [{ opacity: 0 }, { opacity: 0, offset: 0.45 }, { opacity: 1 }];
  const fade = (el: Element) => running.push(animate(el, late, { duration: rise, easing: 'ease-out' }));
  const things = thingsIn(page), now = things.map(placeOf), from = matched(before, now);
  /** 已经排好怎么动的：挪了多少，从哪来；新来的是 null */
  const moved = new Map<Element, { dx: number; dy: number; was: Place } | null>();
  const outer = (el: Element) => {
    let up = el.parentElement;
    while (up && !moved.has(up)) up = up.parentElement;
    return up && { on: moved.get(up)! };
  };
  things.forEach((el, i) => {
    const at = now[i]!, was = from[i] === null ? null : before[from[i]!]!, over = outer(el);
    // 外面那层是新来的：跟着它一起淡进来
    if (over && !over.on) return;
    const [ox, oy] = over ? [over.on.dx, over.on.dy] : [0, 0], far = was !== null && Math.abs(was.top - at.top) > view;
    const seen = [at, was].some((one) => one && one.top < view && one.bottom > 0);
    if (!was || far) {
      moved.set(el, null);
      if (seen) fade(el);
      return;
    }
    const dx = was.left - at.left - ox, dy = was.top - at.top - oy, moves = seen && Math.abs(dx) + Math.abs(dy) >= 1;
    moved.set(el, { was, dx: moves ? dx + ox : ox, dy: moves ? dy + oy : oy });
    if (moves) running.push(animate(el, [{ transform: `translate(${dx}px, ${dy}px)` }, { transform: 'none' }], { duration: slide, easing }));
  });
  for (const el of page.querySelectorAll<HTMLElement>(WORDS)) {
    const on = outer(el)?.on;
    if (on && !idsIn(el).some((id) => on.was.claims.has(id))) fade(el);
  }
  const swap = { duration: tokenMs('--t-control'), easing: 'ease-out' };
  for (const el of page.querySelectorAll(ASIDE)) running.push(animate(el, [{ opacity: 0 }, { opacity: 1 }], swap));
  return () => running.forEach((one) => one.cancel());
}
