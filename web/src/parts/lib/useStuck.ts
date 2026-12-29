// 往下滚时停在顶上的那一条（SectionBar）停住了没有：停住了下面才画一条细线，把钻到它底下的评论隔开；没停住时不画，标题和评论是一体的。
// 在它前面放一个不占高的记号，记号滚出滚动区的上沿就是停住了。
import { useEffect, useRef, useState } from 'react';
import { watchSeen } from './watchSeen';

/** 记号在下面多远都算没过线：比最长的详情还高 */
const FAR = 1_000_000;

export function useStuck() {
  const mark = useRef<HTMLDivElement>(null);
  const [stuck, setStuck] = useState(false);
  useEffect(() => {
    const el = mark.current;
    const scroller = el?.closest<HTMLElement>('.scroller');
    if (!el || !scroller) return;
    // 滚动区让给工具栏的那一截（padding-top）不算：那一条停在它下面。往下多看很远：记号还没露出来也算「没过线」，
    // 从很上面一下跳到底（按 End、回到上回看的地方）才认得出停住了——只看露没露的话，两头都是「没露」，不会报
    const top = Math.round(parseFloat(getComputedStyle(scroller).paddingTop)) || 0;
    const watch = watchSeen((now) => setStuck(!now.isIntersecting), {
      root: scroller,
      rootMargin: `-${top}px 0px ${FAR}px 0px`,
    });
    watch.observe(el);
    return () => watch.disconnect();
  }, []);
  return { mark, stuck };
}
