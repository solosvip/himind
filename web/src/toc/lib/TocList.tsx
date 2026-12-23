// 目录里的一串（左边那一栏和工具栏弹出的小目录共用）：第一级、第二级缩进一档；亮着的那一节字变深，左边细轨上的蓝条滑到它旁边。
// 点一节滑过去（tocStore 里登记的那一篇）；弹出的小目录点了先关掉自己。
import { useLayoutEffect, useRef, useState, type CSSProperties } from 'react';
import { jumpToSection, type TocItem } from './tocStore';

export type { TocItem };


export function TocList({ items, current, onPick }: { items: readonly TocItem[]; current: string | null; onPick?: () => void }) {
  const list = useRef<HTMLElement>(null);
  const [bar, setBar] = useState<{ y: number; h: number } | null>(null);
  useLayoutEffect(() => {
    const lit = list.current?.querySelector<HTMLElement>('.toc-link[data-on]');
    setBar((was) => {
      if (!lit) return null;
      const next = { y: lit.offsetTop, h: lit.offsetHeight };
      return was && was.y === next.y && was.h === next.h ? was : next;
    });
  }, [current, items]);
  return (
    <nav ref={list} className="toc-list">
      <i className="toc-ind" data-on={bar ? '' : undefined} style={bar ? ({ '--y': `${bar.y}px`, '--h': `${bar.h}px` } as CSSProperties) : undefined} />
      {items.map((one) => (
        <button
          key={one.id}
          type="button"
          className="toc-link part-focus"
          data-lv={one.lv}
          data-on={one.id === current ? '' : undefined}
          aria-current={one.id === current ? 'location' : undefined}
          onClick={() => {
            onPick?.();
            jumpToSection(one.id);
          }}
        >
          {one.t}
        </button>
      ))}
    </nav>
  );
}
