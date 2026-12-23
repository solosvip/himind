// 一栏（列表、详情）：滚动区从窗口顶铺到底，工具栏浮在顶上；内容滚到工具栏底下时，工具栏那一条的毛玻璃才出来（DESIGN.md「骨架」）。
// 内容里有作者那一行（titleAfter，推文详情）时，工具栏上的标题（作者）先不写，免得一上来写两遍；那一行滚到工具栏底下看不见了再淡入
// （照新原型 外壳.js 的 watchHead）。第一次画出来就是藏着的：先画出来再藏，慢的机器上看得见它淡出去一下。
// 那一块晚一点才出来、或者换成新画的一份，都跟着看新的（MutationObserver）。
// 内容里有停在顶上的一层（data-pinned，视频详情的播放区，第 33 张工单）时，那一行钻到它底下也算看不见了：这条线跟着播放区缩，跟着滚动量。
import { useLayoutEffect, useRef, useState, type MouseEventHandler, type ReactNode, type Ref } from 'react';
import { Count } from '../../parts';

export interface PaneProps {
  className: string;
  /** 工具栏：左边一组（返回、显示侧栏、关闭）、标题；右边那一组（更多、搜索……）跟各自的工单加 */
  left?: ReactNode;
  /** 标题：字，或者头像加名字（详情的作者） */
  title?: ReactNode;
  /** 内容里这一块（选择器）滚到工具栏底下以后才写标题；不写就一直写着 */
  titleAfter?: string;
  /** 标题后面浅灰小胶囊里的条数（列表有几条，照新原型 外壳.js 的 toolbar）：不写千位逗号、不写「条」，0 不显示（下面的空页面已经说了） */
  count?: number;
  /** 右边那一组（对这一条的操作） */
  right?: ReactNode;
  children: ReactNode;
  /** 摆在这一栏上、不随内容滚的东西（列表的时间轴、滚动时浮出的日期） */
  aside?: ReactNode;
  /** 钉在这一栏最底下的一条（详情的分类、为什么收、复制路径）：滚动区让出它那么高，内容不从它底下过 */
  foot?: ReactNode;
  /** 拿到滚动区（摆在栏上的东西要跟着它） */
  scrollerRef?: Ref<HTMLDivElement>;
  /** 这一栏上点右键（详情出这一条的菜单，待定第 48 张）；按下鼠标那一刻要先记一下选中的字 */
  onMouseDown?: MouseEventHandler<HTMLElement>;
  onContextMenu?: MouseEventHandler<HTMLElement>;
}

/** 滚多少以后毛玻璃全出来 */
const EDGE_FULL = 14;

export function Pane({ className, left, title, titleAfter, count, right, children, aside, foot, scrollerRef, onMouseDown, onContextMenu }: PaneProps) {
  const edge = useRef<HTMLDivElement>(null);
  const bar = useRef<HTMLElement>(null);
  const own = useRef<HTMLDivElement | null>(null);
  const setScroller = (el: HTMLDivElement | null) => {
    own.current = el;
    if (typeof scrollerRef === 'function') scrollerRef(el);
    else if (scrollerRef) scrollerRef.current = el;
  };
  // 那一块滚过去了没有；找不到那一块就一直写着标题
  const [past, setPast] = useState(false);
  // 只看有没有标题：标题每次都是新拼的，跟着它重来会让已经淡入的作者闪一下
  const titled = Boolean(title);
  useLayoutEffect(() => {
    const scroller = own.current;
    const tb = bar.current;
    if (!scroller || !tb || !titled || !titleAfter) return;
    // 工具栏盖着的那一截不算看得见
    const covered = Math.max(0, tb.getBoundingClientRect().bottom - scroller.getBoundingClientRect().top);
    const pinned = () => scroller.querySelector('[data-pinned]');
    // 有停在顶上的那一层：那一行的下沿过了它的下沿（或工具栏的下沿）就算看不见了
    const underPin = () => {
      const pin = pinned();
      if (!pin || !head) return false;
      setPast(head.getBoundingClientRect().bottom < Math.max(pin.getBoundingClientRect().bottom, tb.getBoundingClientRect().bottom));
      return true;
    };
    const watch = new IntersectionObserver(
      ([seen]) => {
        if (seen && !underPin()) setPast(!seen.isIntersecting && seen.boundingClientRect.top < (seen.rootBounds?.top ?? 0));
      },
      { root: scroller, rootMargin: `-${covered}px 0px 0px 0px` },
    );
    const onScroll = () => void underPin();
    scroller.addEventListener('scroll', onScroll, { passive: true });
    // 那一块会换成新画的一份（作者页的资料卡：列表装好以后由长列表重新画），一直看着眼前那一份：
    // 看着换掉的那份，它离开页面时报一次「看不见了」，之后真滚上去也不再报，标题就一直不出来
    let head: Element | null = null;
    const follow = () => {
      const now = scroller.querySelector(titleAfter);
      if (now === head) return;
      if (head) watch.unobserve(head);
      head = now;
      if (head) watch.observe(head);
      else setPast(true);
      underPin();
    };
    follow();
    const swapped = new MutationObserver(follow);
    swapped.observe(scroller, { childList: true, subtree: true });
    return () => {
      swapped.disconnect();
      watch.disconnect();
      scroller.removeEventListener('scroll', onScroll);
    };
  }, [titled, titleAfter]);
  return (
    <section className={`pane ${className}`} data-foot={foot ? '' : undefined} onMouseDown={onMouseDown} onContextMenu={onContextMenu}>
      <div
        ref={setScroller}
        className="scroller"
        onScroll={(event) => {
          const { scrollTop, parentElement } = event.currentTarget;
          if (edge.current) edge.current.style.opacity = String(Math.min(1, scrollTop / EDGE_FULL));
          // 细线全出来了：分隔线那一格把它接到竖线上（shell.css）
          parentElement?.toggleAttribute('data-scrolled', scrollTop >= EDGE_FULL);
        }}
      >
        {children}
      </div>
      {aside}
      {foot && <div className="pane-foot">{foot}</div>}
      <div ref={edge} className="edge" />
      <header ref={bar} className="tb" data-title={titled && titleAfter ? (past ? 'on' : 'later') : undefined}>
        {left}
        <div className="tb-title">
          {title && <h1 className="tb-h">{title}</h1>}
          {title && count ? <Count className="tb-count" value={count} /> : null}
        </div>
        {right && <div className="tb-right">{right}</div>}
      </header>
    </section>
  );
}
