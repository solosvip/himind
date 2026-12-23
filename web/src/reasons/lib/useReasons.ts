// 原因表这一份（快速决策和技能第 14 张，后台的 ReasonAPI）：有哪些、什么顺序、AI 填不填。详情那一行和设置里那一组用的是同一份，
// 一边改了另一边跟着变。第一个用到的来要一回，后台又在了、撤销了什么再要一回；改完换上后台回的。
import { useEffect, useSyncExternalStore } from 'react';
import type { Reason, Reasons, Shell } from '../../bridge';
import { subscribeUndone } from '../../undo';

export interface ReasonStore {
  /** 还没要到是 null */
  now(): Reasons | null;
  load(): Promise<void>;
  /** 改完换上；list 只换表 */
  set(next: Reasons): void;
  setList(change: (was: readonly Reason[]) => Reason[]): void;
  subscribe(listener: () => void): () => void;
}

const stores = new WeakMap<Shell, ReasonStore>();

export function reasonStore(shell: Shell): ReasonStore {
  const had = stores.get(shell);
  if (had) return had;
  let state: Reasons | null = null;
  let turn = 0;
  const listeners = new Set<() => void>();
  const set = (next: Reasons) => {
    // 手上改过的比还在路上的那一回新
    turn += 1;
    state = next;
    for (const listener of listeners) listener();
  };
  const store: ReasonStore = {
    now: () => state,
    set,
    setList: (change) => state && set({ ...state, reasons: change(state.reasons) }),
    async load() {
      const mine = ++turn;
      const result = await shell.filing.reasons.read();
      if (result.ok && mine === turn) set(result.value);
    },
    subscribe(listener) {
      listeners.add(listener);
      return () => listeners.delete(listener);
    },
  };
  stores.set(shell, store);
  shell.subscribe((event) => {
    if (event.type === 'agent' && event.online) void store.load();
  });
  subscribeUndone(() => void store.load());
  return store;
}

/** fresh：打开的时候再要一回（设置里写着每个几条，别处刚记上的要数进去） */
export function useReasons(shell: Shell, { fresh = false }: { fresh?: boolean } = {}): Reasons | null {
  const store = reasonStore(shell);
  useEffect(() => {
    if (fresh || !store.now()) void store.load();
  }, [store, fresh]);
  return useSyncExternalStore(store.subscribe, store.now);
}
