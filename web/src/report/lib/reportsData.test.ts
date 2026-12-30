import { afterEach, beforeEach, describe, expect, test, vi } from 'vitest';
import type { ReportSummary, ShellEvent } from '../../bridge';

const toasts: { text: string; undo?: () => void }[] = [];
vi.mock('../../parts', async (load) => ({
  ...(await load<object>()),
  showToast: (text: string, { actions }: { actions?: { onClick: () => void }[] } = {}) => {
    toasts.push({ text, undo: actions?.[0]?.onClick });
    return { id: toasts.length, close: () => {} };
  },
}));
const { createReportsData } = await import('./reportsData');

const one = (id: number): ReportSummary => ({ id, title: `第 ${id} 份`, state: 'done', beganAt: new Date(0), lead: null, used: 1 });
const ok = <T,>(value: T) => ({ ok: true as const, value });

function desk() {
  const store = { list: [one(2), one(1)], asked: 0, broken: false }, listeners: ((event: ShellEvent) => void)[] = [];
  const reply = () => (store.broken ? { ok: false as const, reason: 'offline' as const, message: '后台没开' } : ok([...store.list]));
  const data = createReportsData({
    subscribe: (listener: (event: ShellEvent) => void) => { listeners.push(listener); return () => {}; },
    reports: {
      list: async () => { store.asked++; return reply(); },
      one: async () => { throw new Error('用不着'); },
      remove: async (id: number) => { if (!store.broken) store.list = store.list.filter((had) => had.id !== id); return reply(); },
      undo: async (id: number) => (id === 1 ? { ok: false as const, reason: 'gone' as const, message: '没有可以撤销的修改' } : reply()),
      reveal: async () => ({ ok: false as const, reason: 'failed' as const, message: '未能获取这份报告的文件位置' }),
      restore: async (id: number) => { store.list = [one(id), ...store.list].sort((a, b) => b.id - a.id); return reply(); },
    },
  });
  const push = async (event: ShellEvent) => { listeners.forEach((tell) => tell(event)); await vi.advanceTimersByTimeAsync(0); };
  return { store, data, push };
}

beforeEach(() => { vi.useFakeTimers(); toasts.length = 0; });
afterEach(() => void vi.useRealTimers());

describe('写过的报告', () => {
  test('用到了才去要；写好、删了后台推一声就再要；断着的又连上了自己接着', async () => {
    const { store, data, push } = desk();
    expect(store.asked, '防：窗口一开就要一份用不着的').toBe(0);
    store.broken = true;
    data.start();
    data.start();
    await vi.advanceTimersByTimeAsync(0);
    expect([store.asked, data.get().status]).toEqual([1, 'offline']);
    store.broken = false;
    await push({ type: 'agent', online: true } as ShellEvent);
    expect(data.get()).toMatchObject({ status: 'ready', reports: [{ id: 2 }, { id: 1 }] });
    store.list = [one(3), ...store.list];
    await push({ type: 'assistant' });
    expect(data.get().reports).toHaveLength(3);
    store.broken = true;
    await push({ type: 'assistant' });
    expect(data.get(), '防：断一下名单就没了').toMatchObject({ status: 'ready', reports: [{ id: 3 }, { id: 2 }, { id: 1 }] });
  });

  test('删掉一份：提示条上能撤销；没删成的照实说，那一份还在', async () => {
    const { store, data } = desk();
    data.start();
    await vi.advanceTimersByTimeAsync(0);
    expect(await data.remove(one(2))).toBe(true);
    expect([data.get().reports.map((had) => had.id), toasts[0]!.text]).toEqual([[1], '已删除报告「第 2 份」']);
    toasts[0]!.undo!();
    await vi.advanceTimersByTimeAsync(0);
    expect(data.get().reports.map((had) => had.id)).toEqual([2, 1]);
    store.broken = true;
    expect(await data.remove(one(1))).toBe(false);
    expect([data.get().reports.length, toasts[1]!.text]).toEqual([2, '未能删除报告：无法连接后台']);
  });

  test('撤掉最近改的一处、在访达中显示：没成的说清为什么（防：点了没有动静）', async () => {
    const { data } = desk();
    await data.undo(2);
    await data.undo(1);
    await data.reveal(2);
    expect(toasts.map((one) => one.text)).toEqual(['已撤销上一次修改', '未能撤销修改：没有可以撤销的修改', '无法在访达中显示：未能获取这份报告的文件位置']);
  });
});
