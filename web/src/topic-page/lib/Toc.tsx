// 左边的目录：来源往下，列页上有哪几节；滚的时候停在顶上，看到哪节哪节加深，点了滑过去。
import { useEffect, useRef, useState, type RefObject } from 'react';
import type { Head } from './outline';
import { slideTo } from './slide';

/** 点了以后节题停在离滚动区顶多远 */
const REST = 104;
/** 节题过了这条线就算看到这一节 */
const LINE = 190;

const headIn = (view: Element, key: string) => view.querySelector(`.tp-art [data-head="${key}"]`);

/** 滑到那一节的节题，停在离顶一截的地方；交回停在哪，没有这一节是 null */
export function slideToHead(view: HTMLElement, key: string): number | null {
  const head = headIn(view, key);
  return head && slideTo(view, view.scrollTop + head.getBoundingClientRect().top - view.getBoundingClientRect().top - REST);
}

interface TocProps {
  heads: readonly Head[];
  /** 一步步看时，这一步动到了哪几节：名字后面一个绿点 */
  lit?: ReadonlySet<string> | null;
  scroller: RefObject<HTMLElement | null>;
}

export function Toc({ heads, lit = null, scroller }: TocProps) {
  const [here, setHere] = useState<string | null>(null);
  const box = useRef<HTMLElement>(null);
  /** 点了目录正滑过去：路上、停下来都亮点的那一节。最后几节够不到那条线，照滚到哪算会亮成别的 */
  const going = useRef<{ top: number; there: boolean } | null>(null);

  useEffect(() => {
    const view = scroller.current!;
    const look = () => {
      const goal = going.current;
      if (goal) {
        if (Math.abs(view.scrollTop - goal.top) < 2) goal.there = true;
        else if (goal.there) going.current = null;
        if (going.current) return;
      }
      const line = view.getBoundingClientRect().top + LINE, end = view.scrollTop > 0 && view.scrollTop + view.clientHeight >= view.scrollHeight - 2;
      const seen = heads.filter(({ key }) => (headIn(view, key)?.getBoundingClientRect().top ?? Infinity) <= line);
      setHere((end ? heads : seen).at(-1)?.key ?? null);
    };
    // 滑到一半自己动手滚：不再等它滑到
    const own = () => (going.current = null);
    look();
    view.addEventListener('scroll', look, { passive: true });
    view.addEventListener('wheel', own, { passive: true });
    return () => {
      view.removeEventListener('scroll', look);
      view.removeEventListener('wheel', own);
    };
  }, [heads, scroller]);

  // 窗口矮、目录自己上下滑着时，让加深的那一节露在看得见的地方
  useEffect(() => {
    const nav = box.current!, lit = nav.querySelector('[aria-current]');
    if (!lit) return;
    const row = lit.getBoundingClientRect(), seen = nav.getBoundingClientRect();
    if (row.top < seen.top + row.height) nav.scrollTop -= seen.top + row.height - row.top;
    else if (row.bottom > seen.bottom - row.height) nav.scrollTop += row.bottom - seen.bottom + row.height;
  }, [here]);

  const go = (key: string) => {
    const top = slideToHead(scroller.current!, key);
    if (top === null) return;
    going.current = { top, there: false };
    setHere(key);
  };

  return (
    <nav className="tp-toc" aria-label="目录" ref={box}>
      <h4>目录</h4>
      <ol>
        {heads.map(({ key, name }) => (
          <li key={key}>
            <button type="button" className="part-focus" aria-current={here === key || undefined} data-lit={lit?.has(key) || undefined} onClick={() => go(key)}>
              {name}
            </button>
          </li>
        ))}
      </ol>
    </nav>
  );
}
