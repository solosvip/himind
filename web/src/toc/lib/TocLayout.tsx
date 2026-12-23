// 长文左边的目录（照新原型 目录.js、样式-阅读.css「目录」）：MD 文件的阅读页在用，以后知识库的条目也用。
// 详情够宽时（铺满窗口，或者窗口很宽）目录是正文左边单独的一栏：正文永远在中间，目录开着关着它都不挪、不变窄，
// 所以正文左右两边都放得下「目录 + 间距」时才摆出来。目录跟着文章停在上面，太长时自己也能上下滑；
// 读到哪一节哪一节亮，左边细轨上的蓝条跟着滑过去。点一节，文章平滑地滑过去（不是直接跳），滑的路上中间那几节不轮流亮。
import { useEffect, useLayoutEffect, useRef, type ReactNode } from 'react';
import { tokenPx } from '../../parts';
import { TocList } from './TocList';
import { tocStore, useToc, type TocItem } from './tocStore';
import './toc.css';

export interface TocLayoutProps {
  items: readonly TocItem[];
  /** 正文那一栏（宽由它自己的 max-width 定） */
  children: ReactNode;
}

/** 目录项对应的元素：id 是「sec-」加目录项的编号 */
const target = (sc: HTMLElement, id: string) => sc.querySelector<HTMLElement>(`[id="sec-${CSS.escape(id)}"]`);

export function TocLayout({ items, children }: TocLayoutProps) {
  const toc = useToc();
  const wrap = useRef<HTMLDivElement>(null);
  const aside = useRef<HTMLElement>(null);
  const latest = useRef(items);
  latest.current = items;

  // 放不放得下：这一块的宽 ≥ 正文那一栏 + 两边各「目录 + 间距」；滑动时亮哪一节；登记怎么滑过去
  useLayoutEffect(() => {
    const el = wrap.current;
    const sc = el?.closest<HTMLElement>('.scroller');
    if (!el || !sc) return;
    let lock = false;
    let frame = 0;
    let unlock = 0;
    const article = () => el.querySelector<HTMLElement>('.toc-main');
    const place = () => {
      const main = article();
      const col = main ? parseFloat(getComputedStyle(main).maxWidth) || main.clientWidth : 0;
      tocStore.setWide(el.clientWidth >= col + 2 * (tokenPx('--toc-w') + tokenPx('--toc-gap')));
    };
    // 工具栏下面那条线：滚动区让给工具栏的那截（padding-top）的下沿，再加标题自己留的 scroll-margin-top，就是滑过去时标题停的地方
    const line = (head: HTMLElement) => sc.getBoundingClientRect().top + (parseFloat(getComputedStyle(sc).paddingTop) || 0) + (parseFloat(getComputedStyle(head).scrollMarginTop) || 0);
    // 读到哪了：标题已经过了那条线的，最后一个；滚到底就是最后一节
    const update = () => {
      const all = latest.current;
      if (!all.length) return;
      let id = all[0]!.id;
      for (const one of all) {
        const head = target(sc, one.id);
        if (head && head.getBoundingClientRect().top <= line(head) + 2) id = one.id;
      }
      if (sc.scrollTop + sc.clientHeight >= sc.scrollHeight - 2) id = all[all.length - 1]!.id;
      tocStore.setCurrent(id);
    };
    const onScroll = () => {
      if (lock) return;
      cancelAnimationFrame(frame);
      frame = requestAnimationFrame(update);
    };
    const settle = () => {
      lock = false;
      clearTimeout(unlock);
      update();
    };
    const jump = (id: string) => {
      const head = target(sc, id);
      if (!head) return;
      const to = head.getBoundingClientRect().top - line(head) + sc.scrollTop;
      // 滑的路上不让中间那几节轮流亮：先亮要去的那一节，停稳了再照位置对一次
      lock = true;
      tocStore.setCurrent(id);
      const top = Math.max(0, Math.min(to, sc.scrollHeight - sc.clientHeight));
      if (Math.abs(sc.scrollTop - top) < 1) return settle();
      sc.scrollTo({ top, behavior: 'smooth' });
      clearTimeout(unlock);
      unlock = window.setTimeout(settle, 1000);
    };
    place();
    update();
    tocStore.register(jump);
    sc.addEventListener('scroll', onScroll, { passive: true });
    sc.addEventListener('scrollend', settle);
    const resized = new ResizeObserver(() => {
      place();
      update();
    });
    resized.observe(el);
    return () => {
      tocStore.register(null);
      sc.removeEventListener('scroll', onScroll);
      sc.removeEventListener('scrollend', settle);
      resized.disconnect();
      cancelAnimationFrame(frame);
      clearTimeout(unlock);
    };
  }, []);

  // 工具栏的目录按钮照这一份列；这一篇换了内容（后台说这一条变了）跟着换
  useLayoutEffect(() => tocStore.list(items), [items]);

  const open = toc.wide && toc.shown;
  // 目录自己滚着时，让亮的那一节露在看得见的地方
  useEffect(() => {
    const nav = aside.current;
    const lit = nav?.querySelector<HTMLElement>('.toc-link[data-on]');
    if (!nav || !lit) return;
    const r = lit.getBoundingClientRect();
    const n = nav.getBoundingClientRect();
    const room = tokenPx('--sp-32');
    if (r.top < n.top + room) nav.scrollTop -= n.top + room - r.top;
    else if (r.bottom > n.bottom - room) nav.scrollTop += r.bottom - n.bottom + room;
  }, [toc.current, open]);

  return (
    <div ref={wrap} className="toc-wrap" data-open={open ? '' : undefined}>
      {open && (
        <aside ref={aside} className="toc-side" aria-label="目录">
          <div className="toc-side-title">目录</div>
          <TocList items={items} current={toc.current} />
        </aside>
      )}
      {children}
    </div>
  );
}
