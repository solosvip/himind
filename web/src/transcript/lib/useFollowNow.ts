// 文字稿跟着滚（2026-12-17 用户在问答台定「跟着滚，你一动就停」）：正在说的那一句快走出看得见的地方时，详情这一栏自己往下滚一截，
// 把它放到看得见那一截靠上三分之一的地方。只在你正跟着看的时候滚：上一句在眼前才滚（在顶上看视频、文字稿还在下面时放起来，不把页面拽下去、不把视频缩小）。
// 正跟着看（那一句在眼前）时自己滚了（触控板、鼠标滚轮、拖滚动条、PageUp/PageDown/Home/End）就不跟了；文字稿还不在眼前时往下滚到它那里不算。
// 那一句不在眼前时出「回到正在说的」，点了滚回去接着跟；点时间线里的时间也接着跟。点播放器、暂停不算自己滚。
// 看得见那一截：工具栏下面（滚动区让给工具栏的 padding-top）、停在顶上的播放区下面（data-pinned），到滚动区底边。
// 只在视频停在顶上的详情里跟（视频详情、小红书视频笔记）：推文、公众号的视频不停在顶上，跟着字滚会把视频滚走。
import { useCallback, useEffect, useRef, useState, type RefObject } from 'react';
import { reducedMotion, scrollParent } from '../../parts';

export interface FollowNow {
  /** 那一句不在眼前、又不跟着了：在上面还是下面（「回到正在说的」的箭头朝哪）；在眼前、跟着、没在放是 null */
  away: 'up' | 'down' | null;
  /** 点「回到正在说的」：滚回去，接着跟 */
  back(): void;
  /** 点了时间线里的时间：接着跟（那一句就在眼前，不用滚） */
  resume(): void;
}

/** 那一句的下沿离看得见那一截的底边不到这么多（像素），就算快走出去了 */
const EDGE = 48;
/** 滚过去以后那一句的上沿停在看得见那一截从上往下这么多（比例）的地方 */
const LAND = 1 / 3;
/** 按了算自己滚的键（↑↓ 是换上一条下一条、空格是开关详情，不算） */
const KEYS = new Set(['PageUp', 'PageDown', 'Home', 'End']);

/** 看得见那一截的上下沿（窗口坐标） */
function seen(scroller: HTMLElement, line: HTMLElement) {
  const box = scroller.getBoundingClientRect();
  let top = box.top + (parseFloat(getComputedStyle(scroller).paddingTop) || 0);
  const pin = scroller.querySelector('[data-pinned]')?.getBoundingClientRect();
  const at = line.getBoundingClientRect();
  // 停在顶上的那一层和这一句左右叠着才挡得住它（左右排的详情里视频在另一边）
  if (pin && pin.left < at.right && pin.right > at.left) top = Math.max(top, pin.bottom);
  return { top, bottom: box.bottom, line: at };
}

/** 这一句在看得见那一截里（露出一点也算） */
function inView(scroller: HTMLElement, line: HTMLElement) {
  const view = seen(scroller, line);
  return view.line.bottom > view.top && view.line.top < view.bottom;
}

/** text：时间线那一块；now：正在说第几句（没在放是 null）；on：这里跟不跟着滚 */
export function useFollowNow(text: RefObject<HTMLElement | null>, now: number | null, on: boolean): FollowNow {
  const [following, setFollowing] = useState(true);
  const [away, setAway] = useState<'up' | 'down' | null>(null);
  const nth = useCallback((k: number | null) => (k === null ? null : (text.current?.querySelectorAll<HTMLElement>('.vt-seg')[k] ?? null)), [text]);
  const line = useCallback(() => nth(now), [nth, now]);
  // 滚的那一下要看那一刻正在说的是哪句（听滚动的那几样只装一回）
  const current = useRef(line);
  current.current = line;
  /** 上一回正在说的是哪一句 */
  const before = useRef<number | null>(null);

  const reveal = useCallback(() => {
    const el = line();
    const scroller = scrollParent(text.current);
    if (!el || !scroller) return;
    const view = seen(scroller, el);
    const target = scroller.scrollTop + view.line.top - (view.top + (view.bottom - view.top) * LAND);
    scroller.scrollTo({ top: Math.max(0, target), behavior: reducedMotion() ? 'auto' : 'smooth' });
  }, [line, text]);

  // 换了一句：跟着、上一句在眼前（正跟着看）的时候，这一句快走出去了（或者跳到上面看不见了）就滚过去
  useEffect(() => {
    const last = before.current;
    before.current = now;
    const el = line();
    const old = nth(last);
    const scroller = scrollParent(text.current);
    if (!on || !following || !el || !old || last === now || !scroller || !inView(scroller, old)) return;
    const view = seen(scroller, el);
    if (view.line.bottom > view.bottom - EDGE || view.line.top < view.top) reveal();
  }, [on, following, now, line, nth, text, reveal]);

  // 正跟着看的时候自己滚：不跟了（滚轮、按键在真滚之前到，那时那一句还在原处）
  useEffect(() => {
    const scroller = on ? scrollParent(text.current) : null;
    if (!scroller) return;
    const stop = () => {
      const el = current.current();
      if (el && inView(scroller, el)) setFollowing(false);
    };
    // 点在滚动区自己身上（不是里面的东西上）是拖滚动条
    const bar = (event: PointerEvent) => event.target === scroller && stop();
    const keys = (event: KeyboardEvent) => KEYS.has(event.key) && !event.metaKey && !event.ctrlKey && !event.altKey && stop();
    scroller.addEventListener('wheel', stop, { passive: true });
    scroller.addEventListener('touchmove', stop, { passive: true });
    scroller.addEventListener('pointerdown', bar);
    window.addEventListener('keydown', keys);
    return () => {
      scroller.removeEventListener('wheel', stop);
      scroller.removeEventListener('touchmove', stop);
      scroller.removeEventListener('pointerdown', bar);
      window.removeEventListener('keydown', keys);
    };
  }, [on, text]);

  // 不跟着的时候看那一句在不在眼前：滚的时候、换了一句时重看
  useEffect(() => {
    const scroller = on && !following ? scrollParent(text.current) : null;
    if (!scroller) {
      setAway(null);
      return;
    }
    const look = () => {
      const el = line();
      if (!el) return setAway(null);
      const view = seen(scroller, el);
      setAway(view.line.bottom <= view.top ? 'up' : view.line.top >= view.bottom ? 'down' : null);
    };
    look();
    scroller.addEventListener('scroll', look, { passive: true });
    return () => scroller.removeEventListener('scroll', look);
  }, [on, following, line, text]);

  const back = useCallback(() => {
    setFollowing(true);
    reveal();
  }, [reveal]);
  const resume = useCallback(() => setFollowing(true), []);
  return { away, back, resume };
}
