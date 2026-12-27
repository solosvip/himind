// 正在翻、「翻译」那一行滚出去看不见了：工具栏上留一个小的进度（TranslateBadge），点了滑回那一行。
// 那一行自己登记（useTranslateWatch）；同时有两处在翻（正文和文字稿）的，写后登记的那处。
import { useEffect, useSyncExternalStore, type RefObject } from 'react';
import { reducedMotion, scrollParent } from '../../parts';

interface Away {
  percent: number;
  back(): void;
}

let away: Away | null = null;
let owner: object | null = null;
const listeners = new Set<() => void>();

function set(who: object, next: Away | null) {
  if (!next && owner !== who) return;
  owner = next ? who : null;
  away = next;
  listeners.forEach((one) => one());
}

const subscribe = (listener: () => void) => {
  listeners.add(listener);
  return () => void listeners.delete(listener);
};

export const useTranslateAway = (): Away | null => useSyncExternalStore(subscribe, () => away);

/** line：「翻译」那一行；percent：翻到百分之几，没在翻、不值得写的是 null */
export function useTranslateWatch(line: RefObject<HTMLElement | null>, percent: number | null): void {
  const on = percent !== null;
  useEffect(() => {
    const el = line.current;
    const scroller = scrollParent(el);
    if (!on || !el || !scroller) return;
    const who = el;
    const back = () => el.scrollIntoView({ block: 'center', behavior: reducedMotion() ? 'auto' : 'smooth' });
    // 工具栏盖着的那一截不算看得见
    const covered = parseFloat(getComputedStyle(scroller).paddingTop) || 0;
    const watch = new IntersectionObserver(
      ([seen]) => {
        if (!seen) return;
        // 整个没画出来（网页切到「原版」）的滑不过去，不留
        const out = !seen.isIntersecting && el.getClientRects().length > 0;
        set(who, out ? { percent: Number(el.dataset.percent ?? 0), back } : null);
      },
      { root: scroller, rootMargin: `-${covered}px 0px 0px 0px` },
    );
    watch.observe(el);
    return () => {
      watch.disconnect();
      set(who, null);
    };
  }, [line, on]);
  useEffect(() => {
    if (percent !== null && owner === line.current && away) set(line.current!, { ...away, percent });
  }, [line, percent]);
}
