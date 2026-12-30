// 写过的报告，一扇窗口一份：侧栏、列在一起的那一页、工具栏上的名字都看它。头一回用到才去要，以后写好、停下、删了，后台推一声就再要一遍。
import { useEffect, useSyncExternalStore } from 'react';
import type { ReportSummary, Result, WindowShell } from '../../bridge';
import { createStore, showToast } from '../../parts';

export interface ReportsState {
  status: 'loading' | 'ready' | 'offline' | 'failed';
  message: string | null;
  /** 新的在前 */
  reports: readonly ReportSummary[];
}

export interface ReportsData {
  get(): ReportsState;
  subscribe(listener: () => void): () => void;
  /** 开始要、跟着变；叫几回都一样 */
  start(): void;
  again(): void;
  /** 删掉一份，提示条上能撤销；没删成回 false */
  remove(one: Pick<ReportSummary, 'id' | 'title'>): Promise<boolean>;
  /** 撤掉最近让助手改的一处 */
  undo(id: number): Promise<void>;
  /** 在访达中显示它那份 MD */
  reveal(id: number): Promise<void>;
}

type DataShell = Pick<WindowShell, 'reports' | 'subscribe'>;
const made = new WeakMap<WindowShell['reports'], ReportsData>();

export function reportsData(shell: DataShell): ReportsData {
  const data = made.get(shell.reports) ?? createReportsData(shell);
  made.set(shell.reports, data);
  return data;
}

const why = (reply: { reason: string; message: string }) => (reply.reason === 'offline' ? '无法连接后台' : reply.message);

export function createReportsData({ reports, subscribe }: DataShell): ReportsData {
  const store = createStore<ReportsState>({ status: 'loading', message: null, reports: [] });
  let started = false, turn = 0;

  /** 几回叠着时只认最后那回 */
  async function take(asking: Promise<Result<ReportSummary[]>>) {
    const mine = ++turn, reply = await asking;
    if (mine === turn) {
      if (reply.ok) store.set({ status: 'ready', message: null, reports: reply.value });
      else if (store.get().status !== 'ready') store.set({ ...store.get(), status: reply.reason === 'offline' ? 'offline' : 'failed', message: reply.message });
    }
    return reply;
  }
  const again = () => void take(reports.list());

  async function restore(id: number) {
    const reply = await take(reports.restore(id));
    if (!reply.ok) showToast(`未能恢复报告：${why(reply)}`, { icon: 'alert' });
  }

  return {
    get: store.get,
    subscribe: store.subscribe,
    start() {
      if (started) return;
      started = true;
      subscribe((event) => {
        if (event.type === 'assistant' || (event.type === 'agent' && event.online)) again();
      });
      again();
    },
    again,
    async remove({ id, title }) {
      const reply = await take(reports.remove(id));
      if (reply.ok) showToast(`已删除报告「${title}」`, { icon: 'trash', actions: [{ label: '撤销', onClick: () => void restore(id) }] });
      else showToast(`未能删除报告：${why(reply)}`, { icon: 'alert' });
      return reply.ok;
    },
    async undo(id) {
      const reply = await take(reports.undo(id));
      if (reply.ok) showToast('已撤销上一次修改', { icon: 'undo' });
      else showToast(`未能撤销修改：${why(reply)}`, { icon: 'alert' });
    },
    async reveal(id) {
      const reply = await reports.reveal(id);
      if (!reply.ok) showToast(`无法在访达中显示：${why(reply)}`, { icon: 'alert' });
    },
  };
}

/** on：用得着才去要 */
export function useReports(shell: DataShell, on = true): ReportsState & { data: ReportsData } {
  const data = reportsData(shell), state = useSyncExternalStore(data.subscribe, data.get);
  useEffect(() => void (on && data.start()), [data, on]);
  return { ...state, data };
}
