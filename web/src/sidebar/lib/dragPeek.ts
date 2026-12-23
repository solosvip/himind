// 拖着内容停在有子分类的分类上，它自己展开；挪到别的分类上，前一个照旧开着，有子分类的新那个也展开；放完（或取消）过一会儿一起收回去
// （快速决策和技能第 16 张；前一个开着不收是 2026-12-14 用户定的，待定第 147 张）。用户自己点开的不归这里管，不收。只是路过不展开：停一小会儿才算。
// 上面的不收，光标下那一行就不会跑：展开只把它下面的往下推。以前是前一个收起来、最上面垫一块一样高的空，用户看着像出了错。
import { useEffect, useRef, useState } from 'react';
import type { Category } from '../../bridge';

/** 停多久才展开 */
const STAY_MS = 260;
/** 放完多久收回去（和自己浮出来的侧栏一样，看得到放进了哪儿） */
const CLOSE_MS = 650;

const NONE: ReadonlySet<number> = new Set();

interface DragPeekOptions {
  tree: readonly Category[];
  /** 用户自己点开着的 */
  isOpen(id: number): boolean;
  dragging: boolean;
  /** 光标下的落点写的那个（cat:3、newcat），不在落点上是 null */
  over: string | null;
}

/** 落点是哪个最上层分类的（子分类算它上一层的）；不是分类是 null */
export function topOf(over: string | null, tree: readonly Category[]): number | null {
  if (!over?.startsWith('cat:')) return null;
  const on = tree.find((one) => one.id === Number(over.slice('cat:'.length)));
  return on ? (on.parent ?? on.id) : null;
}

/** 这回拖着时自己展开了哪几个分类 */
export function useDragPeek({ tree, isOpen, dragging, over }: DragPeekOptions): ReadonlySet<number> {
  const [peek, setPeek] = useState<ReadonlySet<number>>(NONE);
  const latest = useRef({ tree, isOpen });
  latest.current = { tree, isOpen };
  const top = dragging ? topOf(over, tree) : null;

  useEffect(() => {
    if (!dragging || top === null || peek.has(top)) return;
    const timer = setTimeout(() => {
      const now = latest.current;
      if (!now.isOpen(top) && now.tree.some((one) => one.parent === top)) setPeek((was) => new Set(was).add(top));
    }, STAY_MS);
    return () => clearTimeout(timer);
  }, [dragging, top, peek]);

  useEffect(() => {
    if (dragging) return;
    const timer = setTimeout(() => setPeek(NONE), CLOSE_MS);
    return () => clearTimeout(timer);
  }, [dragging]);

  return peek;
}
