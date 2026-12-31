import { afterEach, beforeEach, describe, expect, test, vi } from 'vitest';
import type { ReportSummary, ShellEvent } from '../../bridge';

const toasts: { text: string; undo?: () => void }[] = [], asked: { title: string; facts?: unknown }[] = [];
let agreed = true;
vi.mock('../../parts', async (load) => ({
  ...(await load<object>()),
  showToast: (text: string, { actions }: { actions?: { onClick: () => void }[] } = {}) => {
    toasts.push({ text, undo: actions?.[0]?.onClick });
    return { id: toasts.length, close: () => {} };
  },
  askConfirm: async ({ title, facts }: { title: string; facts?: unknown }) => { asked.push({ title, facts }); return agreed; },
}));
const { createReportsData } = await import('./reportsData');

const one = (id: number): ReportSummary => ({ id, title: `第 ${id} 份`, state: 'done', beganAt: new Date(0), lead: null, used: 1 });
const ok = <T,>(value: T) => ({ ok: true as const, value });
const ids = (all: readonly ReportSummary[]) => all.map((had) => had.id);

function desk() {
  const store = { list: [one(2), one(1)], bin: [] as ReportSummary[], asked: 0, broken: false }, listeners: ((event: ShellEvent) => void)[] = [];
  const offline = { ok: false as const, reason: 'offline' as const, message: '后台没开' };
  const reply = () => (store.broken ? offline : ok({ reports: [...store.list], trashed: [...store.bin] }));
  /** 从一摞挪到另一摞 */
  const move = (id: number, from: 'list' | 'bin', to: 'list' | 'bin' | null) => {
    const its = store.broken ? undefined : store[from].find((had) => had.id === id);
    if (its) store[from] = store[from].filter((had) => had !== its);
    if (its && to) store[to] = [its, ...store[to]].sort((a, b) => b.id - a.id);
    return reply();
  };
  const data = createReportsData({
    subscribe: (listener: (event: ShellEvent) => void) => { listeners.push(listener); return () => {}; },
    reports: {
      list: async () => { store.asked++; return reply(); },
      one: async () => { throw new Error('用不着'); },
      rename: async (id: number, title: string) => {
        if (!store.broken) store.list = store.list.map((had) => (had.id === id ? { ...had, title } : had));
        return reply();
      },
      remove: async (id: number) => move(id, 'list', 'bin'),
      purge: async (ids: readonly number[]) => { ids.forEach((id) => move(id, 'bin', null)); return reply(); },
      undo: async (id: number) => (id === 1 ? { ok: false as const, reason: 'gone' as const, message: '没有可以撤销的修改' } : reply()),
      reveal: async () => ({ ok: false as const, reason: 'failed' as const, message: '未能获取这份报告的文件位置' }),
      restore: async (id: number) => move(id, 'bin', 'list'),
    },
  });
  const push = async (event: ShellEvent) => { listeners.forEach((tell) => tell(event)); await vi.advanceTimersByTimeAsync(0); };
  return { store, data, push };
}

beforeEach(() => { vi.useFakeTimers(); toasts.length = 0; asked.length = 0; agreed = true; });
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

  test('移到废纸篓：提示条上能撤销；没移成的照实说，那一份还在', async () => {
    const { store, data } = desk();
    data.start();
    await vi.advanceTimersByTimeAsync(0);
    expect(await data.remove(one(2))).toBe(true);
    expect([ids(data.get().reports), ids(data.get().trashed), toasts[0]!.text]).toEqual([[1], [2], '已将报告「第 2 份」移到废纸篓']);
    toasts[0]!.undo!();
    await vi.advanceTimersByTimeAsync(0);
    expect([ids(data.get().reports), ids(data.get().trashed)]).toEqual([[2, 1], []]);
    store.broken = true;
    expect(await data.remove(one(1))).toBe(false);
    expect([data.get().reports.length, toasts[1]!.text]).toEqual([2, '未能将报告移到废纸篓：无法连接后台']);
  });

  test('彻底删除、清空：都先确认，没点头的一份都不动；没删成的照实说', async () => {
    const { store, data } = desk();
    data.start();
    await vi.advanceTimersByTimeAsync(0);
    await data.empty();
    expect(asked, '防：空着的废纸篓也弹一回确认').toEqual([]);
    await data.remove(one(1));
    await data.remove(one(2));
    agreed = false;
    await data.purge(one(1));
    await data.empty();
    expect([ids(data.get().trashed), asked[0], asked[1]]).toEqual([
      [2, 1], { title: '彻底删除报告「第 1 份」？', facts: undefined }, { title: '清空报告的废纸篓？', facts: [['将彻底删除', '2 份']] },
    ]);
    agreed = true;
    await data.purge(one(1));
    expect(ids(data.get().trashed)).toEqual([2]);
    store.broken = true;
    await data.empty();
    expect([ids(data.get().trashed), toasts.at(-1)!.text]).toEqual([[2], '未能删除报告：无法连接后台']);
    store.broken = false;
    await data.empty();
    expect(data.get().trashed).toEqual([]);
  });

  test('改名：名单跟着变；没改成的提示条上能接着改（防：打好的字白打了）', async () => {
    const { store, data } = desk(), again = vi.fn();
    data.start();
    await vi.advanceTimersByTimeAsync(0);
    expect([await data.rename(one(2), '纸船折法', again), data.get().reports[0]!.title, toasts]).toEqual([true, '纸船折法', []]);
    store.broken = true;
    expect(await data.rename(one(2), '纸鲸', again)).toBe(false);
    toasts[0]!.undo!();
    expect([toasts[0]!.text, again.mock.calls.length]).toEqual(['未能重命名报告：无法连接后台', 1]);
  });

  test('撤掉最近改的一处、在访达中显示：没成的说清为什么（防：点了没有动静）', async () => {
    const { data } = desk();
    await data.undo(2);
    await data.undo(1);
    await data.reveal(2);
    expect(toasts.map((one) => one.text)).toEqual(['已撤销上一次修改', '未能撤销修改：没有可以撤销的修改', '无法在访达中显示：未能获取这份报告的文件位置']);
  });
});
