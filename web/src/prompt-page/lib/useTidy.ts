// 摊开着哪几个合集，跟着名单收拾：没有了的不再记着摊开；正看着的那条收在没摊开的合集里（撤销以后回来的），把合集摊开。
import { useEffect } from 'react';
import type { Prompts, Shelf } from '../../prompts';
import { bundlesIn, withHome } from './entries';

export function useTidy({ store, view: { open, spread } }: Prompts, shelves: readonly Shelf[]) {
  useEffect(() => {
    const here = new Set(bundlesIn(shelves).map((one) => one.key)), next = withHome(spread.filter((key) => here.has(key)), shelves, open);
    if (next.length !== spread.length || next.some((key, n) => key !== spread[n])) store.set({ spread: next });
  }, [open, spread, shelves, store]);
}
