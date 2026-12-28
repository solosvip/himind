// 大字和墙之间那一行的位置（连不上后台、整理不动了）。它来了、走了、折了行：看得见它的，下面的一起滑过去；
// 已经滚过它的，滚动量跟着补，眼前的一动不动（苹果的浏览器内核自己不补）。
// 它写在墙前面，一起变的时候它先量：墙重排时照挪好的位置算，不会滑两遍。
import { useCallback, useLayoutEffect, useRef, type ReactNode } from 'react';
import { reducedMotion, scrollParent, tokenMs, tokenText } from '../../parts';

export interface NoticeLineProps {
  /** 正拖着窗口：直接到位 */
  still: boolean;
  /** 下面的挪了 */
  onMoved(): void;
  children: ReactNode;
}

export function NoticeLine(props: NoticeLineProps) {
  const root = useRef<HTMLDivElement>(null), high = useRef<number | null>(null), latest = useRef(props);
  latest.current = props;
  const measure = useCallback(() => {
    const el = root.current, area = scrollParent(el);
    if (!el || !area) return;
    const was = high.current, now = (high.current = el.offsetHeight), by = now - (was ?? now), { still, onMoved } = latest.current;
    if (!by) return;
    const lid = parseFloat(getComputedStyle(area).paddingTop) || 0, passed = el.getBoundingClientRect().top < area.getBoundingClientRect().top + lid;
    if (passed) area.scrollTop += by;
    else if (!still && !reducedMotion()) {
      const from = { transform: `translateY(${-by}px)` };
      el.nextElementSibling?.animate([from, { transform: 'none' }], { duration: tokenMs('--t-layout'), easing: tokenText('--ease-layout') });
    }
    onMoved();
  }, []);
  useLayoutEffect(measure);
  // 里面自己变的（收起来、窗口窄了折行）
  useLayoutEffect(() => {
    const resized = new ResizeObserver(measure);
    resized.observe(root.current!);
    return () => resized.disconnect();
  }, [measure]);
  return (
    <div ref={root} className="prompt-line">
      {props.children}
    </div>
  );
}
