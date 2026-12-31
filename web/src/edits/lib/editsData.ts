// 助手改过的几批，一扇窗口一份：侧栏那一组、列在一起的那一页和工具栏上的名字看它。平时只要最近的几十批，打开那一页才要全。
import { useEffect, useSyncExternalStore } from 'react';
import type { EditList, Result, WindowShell } from '../../bridge';
import { createPushed, type Pushed } from './pushed';

type DataShell = Pick<WindowShell, 'edits' | 'subscribe'>;

export interface EditsState extends EditList {
  status: 'loading' | 'ready' | 'offline' | 'failed';
  message: string | null;
}

export interface EditsData extends Pushed<EditsState> {
  /** 以后都要全 */
  whole(): void;
}

const made = new WeakMap<WindowShell['edits'], EditsData>();

export function editsData(shell: DataShell): EditsData {
  const data = made.get(shell.edits) ?? createEditsData(shell);
  made.set(shell.edits, data);
  return data;
}

export function createEditsData({ edits, subscribe }: DataShell): EditsData {
  const first: EditsState = { status: 'loading', message: null, batches: [], total: 0 };
  let all = false;
  /** 头一回就没要到的写着为什么；要到过的留着上回的 */
  async function ask(): Promise<Result<EditsState>> {
    const reply = await edits.list(all);
    if (reply.ok) return { ok: true, value: { status: 'ready', message: null, ...reply.value } };
    if (data.get().status === 'ready') return reply;
    return { ok: true, value: { ...first, status: reply.reason === 'offline' ? 'offline' : 'failed', message: reply.message } };
  }
  const data = createPushed(subscribe, ask, first);
  return {
    ...data,
    whole() {
      if (all) return;
      all = true;
      void data.again();
    },
  };
}

/** on：用得着才去要 */
export function useEdits(shell: DataShell, on = true): EditsState {
  const data = editsData(shell), list = useSyncExternalStore(data.subscribe, data.get);
  useEffect(() => void (on && data.start()), [data, on]);
  return list;
}
