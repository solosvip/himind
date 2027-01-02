// 点卡片里的小图：滚回正文里那一张。图带着文件名的照文件名认，别的照地址认；正文里没有（原版在另一个框里）回 false，由用它的地方放大来看。
// 一次只露一张的那种（图文的轮播），那张图可能还在框外面：说一声，由它自己翻过去，这里只滚到整块（直接滚那张图会把整排带歪）。
import { useEffect, type RefObject } from 'react';
import type { ItemPicture } from '../../bridge';

const EVENT = 'himind:show-picture';

export function showPicture(root: ParentNode | null, { file, src }: ItemPicture): boolean {
  const named = root?.querySelector(`[data-picture="${CSS.escape(file)}"]`);
  const at = named ?? [...(root?.querySelectorAll('img') ?? [])].find((img) => img.getAttribute('src') === src && !img.closest('.pt'));
  if (!at) return false;
  at.dispatchEvent(new Event(EVENT, { bubbles: true }));
  (at.closest('[data-flips]') ?? at).scrollIntoView({ block: 'center', behavior: 'smooth' });
  return true;
}

/** 一次只露一张的那一块（写着 data-flips）接这个：要看里面的哪一张 */
export function useShownPicture(box: RefObject<HTMLElement | null>, onShow: (picture: Element) => void) {
  useEffect(() => {
    const el = box.current, show = (event: Event) => event.target instanceof Element && onShow(event.target);
    el?.addEventListener(EVENT, show);
    return () => el?.removeEventListener(EVENT, show);
  }, [box, onShow]);
}
