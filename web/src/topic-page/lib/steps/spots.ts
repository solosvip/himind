// 分步时点了页上的一处，回到整页以后找回那一处：剪掉的字都回来了，第几块、第几行跟着变，照同一段、同样几个字找。
import type { Chosen } from '../plan';
import { piecesOf } from '../thread';

/** 点的那一处写着什么、在窗口哪么高 */
export interface Landing extends Chosen {
  text: string;
  top: number;
}

export function landingOf(art: Element, chosen: Chosen): Landing | null {
  const piece = piecesOf(art, chosen)[0];
  return piece ? { ...chosen, text: piece.textContent ?? '', top: piece.getBoundingClientRect().top } : null;
}

const partOf = (spot: string | null | undefined) => spot?.split('.')[0];

/** 找回那一处，把它滚到原来那么高；交回它现在的 data-spot */
export function landOn(view: HTMLElement, { claim, spot, text, top }: Landing): string | null {
  const all = [...view.querySelectorAll<HTMLElement>(`.tp-art [data-claim~="${claim}"]`)];
  const near = all.filter((one) => partOf(one.dataset.spot) === partOf(spot));
  const piece = near.find((one) => one.textContent === text) ?? near[0] ?? all[0];
  if (!piece) return null;
  view.scrollTop += piece.getBoundingClientRect().top - top;
  return piece.dataset.spot ?? null;
}

/** 一句在页上的那一处亮一下 */
export function flash(art: Element, claim: string): void {
  for (const piece of piecesOf(art, { claim, spot: null })) {
    const mark = piece.closest<HTMLElement>('.tp-tr') ?? piece;
    mark.removeAttribute('data-flash');
    void mark.offsetWidth;
    mark.setAttribute('data-flash', '');
    mark.addEventListener('animationend', () => mark.removeAttribute('data-flash'), { once: true });
  }
}
