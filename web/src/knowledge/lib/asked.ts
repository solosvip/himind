// 问后台要来的一份知识库数据：存着，回到那一页马上有；知识库变了、后台重新连上、过了零点时再要一次。要不到时留着上次的。
import type { Result, Shell } from '../../bridge';
import { onNewDay } from '../../shared';

export type Asked<T> =
  | { phase: 'loading' }
  | { phase: 'ready'; value: T }
  | { phase: 'failed'; offline: boolean; message: string };

export interface Ask<T> {
  get(): Asked<T>;
  subscribe(listener: () => void): () => void;
  /** 再要一次 */
  again(): void;
  /** 手上这一份先照这个改掉，不等后台（标星） */
  patch(change: (value: T) => T): void;
}

/** 一声「知识库变了」要不要再要：默认管内容——带的号全是拆解进度的（j 开头）不用管 */
export const contentChanged = (ids?: string[]) => !ids?.length || !ids.every((id) => id.startsWith('j'));

export function createAsk<T>(shell: Pick<Shell, 'subscribe'>, ask: () => Promise<Result<T>>, cares = contentChanged): Ask<T> {
  let state: Asked<T> = { phase: 'loading' };
  let asked = 0;
  const listeners = new Set<() => void>();
  const set = (next: Asked<T>) => {
    state = next;
    for (const listener of listeners) listener();
  };
  const again = () => {
    const mine = ++asked;
    // 上一回没要到的，再要时先回到「正在要」
    if (state.phase === 'failed') set({ phase: 'loading' });
    void ask().then((result) => {
      if (mine !== asked) return;
      if (result.ok) set({ phase: 'ready', value: result.value });
      else if (state.phase !== 'ready') set({ phase: 'failed', offline: result.reason === 'offline', message: result.message });
    });
  };
  let online: boolean | null = null;
  // 没有页面在看的那几份，变了先记着，等有人看再要：翻过几十页以后，改一下不至于几十份一起要
  let stale = false;
  const changed = () => {
    if (listeners.size) again();
    else stale = true;
  };
  shell.subscribe((event) => {
    if (event.type === 'kb' && cares(event.ids)) changed();
    if (event.type === 'agent') {
      if (event.online && online === false) changed();
      online = event.online;
    }
  });
  onNewDay(changed);
  again();
  return {
    get: () => state,
    subscribe(listener) {
      listeners.add(listener);
      if (stale) {
        stale = false;
        again();
      }
      return () => void listeners.delete(listener);
    },
    again,
    patch(change) {
      if (state.phase === 'ready') set({ phase: 'ready', value: change(state.value) });
    },
  };
}
