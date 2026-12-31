// 助手改过的几批，一扇窗口一份：侧栏那一组和工具栏上的名字看它。
import { useEffect, useSyncExternalStore } from 'react';
import type { EditSummary, WindowShell } from '../../bridge';
import { createPushed, type Pushed } from './pushed';

type DataShell = Pick<WindowShell, 'edits' | 'subscribe'>;

/** 新的在前 */
export type EditsData = Pushed<readonly EditSummary[]>;

const made = new WeakMap<WindowShell['edits'], EditsData>();

export function editsData(shell: DataShell): EditsData {
  const data = made.get(shell.edits) ?? createEditsData(shell);
  made.set(shell.edits, data);
  return data;
}

export const createEditsData = ({ edits, subscribe }: DataShell): EditsData => createPushed<readonly EditSummary[]>(subscribe, () => edits.list(), []);

/** on：用得着才去要 */
export function useEdits(shell: DataShell, on = true): readonly EditSummary[] {
  const data = editsData(shell), list = useSyncExternalStore(data.subscribe, data.get);
  useEffect(() => void (on && data.start()), [data, on]);
  return list;
}
