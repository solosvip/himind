// 从条目页点来源或原话回到那条收藏：详情里把那一句标黄、滚过去（用搜索的那一套高亮）。
// 那条收藏一直开着就一直标着，换到别的收藏就忘掉。
import { useEffect, useRef, useSyncExternalStore } from 'react';

type Held = { item: number; words: readonly string[] } | null;

let held: Held = null;
const listeners = new Set<() => void>();
const subscribe = (listener: () => void) => {
  listeners.add(listener);
  return () => void listeners.delete(listener);
};
const set = (next: Held) => {
  held = next;
  for (const listener of listeners) listener();
};

export function markSource(item: number, quote: string | undefined): void {
  // 详情里一段一段画的：跨行的原话一行一行找
  const words = quote?.split(/\n+/).map((line) => line.trim()).filter(Boolean);
  set(words?.length ? { item, words } : null);
}

/** 详情开着的是 shown：要标的那一句（没有是 undefined） */
export function useSourceMarks(shown: number | null | undefined): readonly string[] | undefined {
  const mark = useSyncExternalStore(subscribe, () => held);
  const seen = useRef<Held>(null);
  useEffect(() => {
    if (!mark) return;
    if (shown === mark.item) seen.current = mark;
    else if (seen.current === mark) set(null);
  }, [mark, shown]);
  return mark && mark.item === shown ? mark.words : undefined;
}
