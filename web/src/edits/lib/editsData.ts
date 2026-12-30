// 助手改过的几批，一扇窗口一份：侧栏那一组和工具栏上的名字看它。头一回用到才去要，以后改了、撤了，后台推一声就再要一遍。
import { useEffect, useSyncExternalStore } from 'react';
import type { EditSummary, WindowShell } from '../../bridge';
import { createStore } from '../../parts';

type DataShell = Pick<WindowShell, 'edits' | 'subscribe'>;

export interface EditsData {
  /** 新的在前 */
  get(): readonly EditSummary[];
  subscribe(listener: () => void): () => void;
  /** 开始要、跟着变；叫几回都一样 */
  start(): void;
}

const made = new WeakMap<WindowShell['edits'], EditsData>();

export function editsData(shell: DataShell): EditsData {
  const data = made.get(shell.edits) ?? createEditsData(shell);
  made.set(shell.edits, data);
  return data;
}

export function createEditsData({ edits, subscribe }: DataShell): EditsData {
  const store = createStore<readonly EditSummary[]>([]);
  let started = false, turn = 0;
  /** 几回叠着时只认最后那回；没要到留着上回的 */
  async function again() {
    const mine = ++turn, reply = await edits.list();
    if (mine === turn && reply.ok) store.set(reply.value);
  }
  return {
    get: store.get,
    subscribe: store.subscribe,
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

/** on：用得着才去要 */
export function useEdits(shell: DataShell, on = true): readonly EditSummary[] {
  const data = editsData(shell), list = useSyncExternalStore(data.subscribe, data.get);
  useEffect(() => void (on && data.start()), [data, on]);
  return list;
}
