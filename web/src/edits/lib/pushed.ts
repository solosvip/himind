// 跟着后台变的一样东西，一扇窗口一份（改过几批的名单、每日检查那张单子）：头一回用到才去要，以后推一声「assistant」、断了又连上，就再要一遍。
import type { Result, WindowShell } from '../../bridge';
import { createStore } from '../../parts';

export interface Pushed<T> {
  get(): T;
  subscribe(listener: () => void): () => void;
  /** 开始要、跟着变；叫几回都一样 */
  start(): void;
  /** 现在就再要一遍 */
  again(): Promise<Result<T>>;
}

export function createPushed<T>(subscribe: WindowShell['subscribe'], ask: () => Promise<Result<T>>, first: T): Pushed<T> {
  const store = createStore<T>(first);
  let started = false, turn = 0;
  /** 几回叠着时只认最后那回；没要到留着上回的 */
  async function again() {
    const mine = ++turn, reply = await ask();
    if (mine === turn && reply.ok) store.set(reply.value);
    return reply;
  }
  return {
    get: store.get,
    subscribe: store.subscribe,
    again,
    start() {
      if (started) return;
      started = true;
      subscribe((event) => {
        if (event.type === 'assistant' || (event.type === 'agent' && event.online)) void again();
      });
      void again();
    },
  };
}
