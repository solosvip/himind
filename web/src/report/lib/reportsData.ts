// 写过的报告，一扇窗口一份：侧栏、列在一起的那一页、废纸篓、工具栏上的名字都看它。头一回用到才去要，以后写好、停下、改了名、移走了，后台推一声就再要一遍。
import { useEffect, useSyncExternalStore } from 'react';
import type { ReportShelf, ReportSummary, Result, WindowShell } from '../../bridge';
import { askConfirm, createStore, showToast } from '../../parts';

export interface ReportsState {
  status: 'loading' | 'ready' | 'offline' | 'failed';
  message: string | null;
  /** 新的在前 */
  reports: readonly ReportSummary[];
  /** 废纸篓里的，刚移进去的在前 */
  trashed: readonly ReportSummary[];
}

type One = Pick<ReportSummary, 'id' | 'title'>;

export interface ReportsData {
  get(): ReportsState;
  subscribe(listener: () => void): () => void;
  /** 开始要、跟着变；叫几回都一样 */
  start(): void;
  again(): void;
  /** 改名。again：没改成时，提示条上多一颗「接着改」 */
  rename(one: One, title: string, again?: () => void): Promise<boolean>;
  /** 移到废纸篓，提示条上能撤销；没移成回 false */
  remove(one: One): Promise<boolean>;
  /** 从废纸篓放回来 */
  restore(id: number): Promise<void>;
  /** 彻底删除废纸篓里的一份；清空。都先确认 */
  purge(one: One): Promise<void>;
  empty(): Promise<void>;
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

const GONE = '删除后无法恢复，也不能用 ⌘Z 撤销。原收藏不受影响。';
const why = (reply: { reason: string; message: string }) => (reply.reason === 'offline' ? '无法连接后台' : reply.message);

export function createReportsData({ reports, subscribe }: DataShell): ReportsData {
  const store = createStore<ReportsState>({ status: 'loading', message: null, reports: [], trashed: [] });
  let started = false, turn = 0;

  /** 几回叠着时只认最后那回 */
  async function take(asking: Promise<Result<ReportShelf>>) {
    const mine = ++turn, reply = await asking;
    if (mine === turn) {
      if (reply.ok) store.set({ status: 'ready', message: null, ...reply.value });
      else if (store.get().status !== 'ready') store.set({ ...store.get(), status: reply.reason === 'offline' ? 'offline' : 'failed', message: reply.message });
    }
    return reply;
  }
  const again = () => void take(reports.list());

  async function restore(id: number) {
    const reply = await take(reports.restore(id));
    if (!reply.ok) showToast(`未能放回报告：${why(reply)}`, { icon: 'alert' });
  }

  async function purge(ids: readonly number[]) {
    const reply = await take(reports.purge(ids));
    if (!reply.ok) showToast(`未能删除报告：${why(reply)}`, { icon: 'alert' });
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
    async rename({ id }, title, again) {
      const reply = await take(reports.rename(id, title)), actions = again && [{ label: '接着改', onClick: again }];
      if (!reply.ok) showToast(`未能重命名报告：${why(reply)}`, { icon: 'alert', actions });
      return reply.ok;
    },
    async remove({ id, title }) {
      const reply = await take(reports.remove(id));
      if (reply.ok) showToast(`已将报告「${title}」移到废纸篓`, { icon: 'trash', actions: [{ label: '撤销', onClick: () => void restore(id) }] });
      else showToast(`未能将报告移到废纸篓：${why(reply)}`, { icon: 'alert' });
      return reply.ok;
    },
    restore,
    async purge({ id, title }) {
      if (await askConfirm({ title: `彻底删除报告「${title}」？`, detail: GONE })) await purge([id]);
    },
    async empty() {
      const ids = store.get().trashed.map((one) => one.id), facts = [['将彻底删除', `${ids.length} 份`] as const];
      if (ids.length && (await askConfirm({ title: '清空报告的废纸篓？', facts, detail: GONE, confirmLabel: '清空废纸篓' }))) await purge(ids);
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
