// 底下那个框现在怎么样：开着没有、打了什么字、放着哪些条件、正在挑哪一种。⌘F、⇧⌘F、工具栏的放大镜都只是叫 openBar，框照这一份画。
// 点到别处：收起来，打了一半的字和条件还在，回来接着打；一个字都没有的，条件也不留。Esc 是不要了，一起清掉。
import { useSyncExternalStore } from 'react';
import { createStore } from '../../parts';
import { BLANK, type Conditions, type Kind } from '../../search';

export interface Bar {
  /** 开着：光标在里面 */
  on: boolean;
  text: string;
  /** 放着的条件；打的字在 text 里，不在这里 */
  query: Conditions;
  /** 正在从上面列的里头挑哪一种条件；挑的时候框里打的字先收在 kept 里，挑完放回去 */
  picking: Kind | null;
  kept: string;
  /** 每叫开一回加一：光标放进去，里面的字全选上 */
  turn: number;
}

const START: Bar = { on: false, text: '', query: BLANK, picking: null, kept: '', turn: 0 };
export const bar = createStore(START);
export const useBar = () => useSyncExternalStore(bar.subscribe, bar.get);

const set = (change: Partial<Bar>) => bar.set({ ...bar.get(), ...change });

/** 叫开它，放好这些条件；没写的什么条件都不放。条件里没带字的，打了一半的接着用 */
export function openBar(query: Conditions | null = null) {
  const { text, turn, picking, kept } = bar.get(), draft = picking ? kept : text;
  set({ on: true, query: { ...(query ?? BLANK), q: '' }, text: query?.q || draft, picking: null, kept: '', turn: turn + 1 });
}

/** 点进框里：接着上回的 */
export const enterBar = () => bar.get().on || set({ on: true });

/** 点到别处去了 */
export function leaveBar() {
  const { on, text, kept, picking, query } = bar.get(), draft = picking ? kept : text;
  if (on) set({ on: false, picking: null, kept: '', text: draft, query: draft.trim() ? query : BLANK });
}

/** 不要了、已经搜了 */
export const clearBar = () => set({ ...START, turn: bar.get().turn });

export const typeInBar = (text: string) => set({ text });
export const putQuery = (query: Conditions) => set({ query });

export function startPick(kind: Kind) {
  const { picking, text, kept } = bar.get();
  set({ picking: kind, text: '', kept: picking ? kept : text });
}
export const endPick = () => set({ picking: null, text: bar.get().kept, kept: '' });

/** 挑好了一个：打着字找到的，那几个字已经变成胶囊了，不留 */
export function pickedOne(query: Conditions) {
  const { picking, kept } = bar.get();
  set({ query, picking: null, text: picking ? kept : '', kept: '' });
}
