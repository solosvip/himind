// 侧栏里有子分类的那几个分类，现在哪几个展开着（快速决策和技能第 16 张，2026-12-14 用户定）：
// 点一下名字展开、再点一下收起，能同时展开几个；打开 himind 时都收着，不记上次的。各来源共用一份，进一趟设置回来还在。
// 看到子分类时（⌘K 跳过去、退回来、刚建好、正看着它时给它换了地方）它上一层自己展开：选着的那一行不能藏着。
import { useCallback, useLayoutEffect, useMemo, useState } from 'react';
import type { Category } from '../../bridge';

export interface OpenBranches {
  has(id: number): boolean;
  toggle(id: number): void;
  open(id: number): void;
}

/** here：现在在看哪个分类（不在看分类是 null、'none'） */
export function useOpenBranches(tree: readonly Category[], here: number | 'none' | null): OpenBranches {
  const [ids, setIds] = useState<ReadonlySet<number>>(() => new Set());
  const open = useCallback((id: number) => setIds((was) => (was.has(id) ? was : new Set([...was, id]))), []);
  const toggle = useCallback((id: number) => {
    setIds((was) => {
      const next = new Set(was);
      if (!next.delete(id)) next.add(id);
      return next;
    });
  }, []);
  const above = tree.find((one) => one.id === here)?.parent ?? null;
  useLayoutEffect(() => {
    if (above !== null) open(above);
  }, [here, above, open]);
  return useMemo(() => ({ has: (id) => ids.has(id), toggle, open }), [ids, toggle, open]);
}
