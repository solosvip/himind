import { afterEach, beforeEach, expect, test, vi } from 'vitest';
import type { Item, Report, ReportSource, ShellEvent } from '../../bridge';
import { createReportFeed } from './reportFeed';

const item = (id: number, lead = `第 ${id} 条`) => ({ id, lead }) as Item;
const source = (id: number, lead?: string): ReportSource =>
  ({ key: `x/${id}`, group: 'item', kind: 'item', title: `第 ${id} 条`, note: null, id, item: item(id, lead), gone: false });
const report = (change: Partial<Report> = {}): Report => ({
  id: 4, title: '纸船怎么折', asked: '', state: 'done', checking: false, problem: null, beganAt: new Date(0), edits: 0,
  blocks: [{ kind: 'text', text: '两种折法' }], sources: [source(7), source(8)], ...change,
});

function desk(first: Report) {
  const store: { now: Report | null; asked: number } = { now: first, asked: 0 }, listeners = new Set<(event: ShellEvent) => void>();
  const feed = createReportFeed({
    subscribe: (listener: (event: ShellEvent) => void) => { listeners.add(listener); return () => void listeners.delete(listener); },
    reports: {
      one: async () => {
        store.asked++;
        return store.now ? { ok: true, value: structuredClone(store.now) } : { ok: false, reason: 'gone', message: '找不到这份报告' };
      },
    },
  } as unknown as Parameters<typeof createReportFeed>[0], 4);
  const push = async (event: ShellEvent) => { listeners.forEach((tell) => tell(event)); await vi.advanceTimersByTimeAsync(0); };
  return { store, feed, push, settle: () => vi.advanceTimersByTimeAsync(0) };
}

beforeEach(() => void vi.useFakeTimers());
afterEach(() => void vi.useRealTimers());

test('凭的那几条收藏就是一张列表：打开、标星都照旧用；收藏变了只在用到它时再要', async () => {
  const { store, feed, push, settle } = desk(report());
  feed.start();
  await settle();
  expect(feed.snapshot()).toMatchObject({ status: 'ready', total: 2, items: [{ id: 7 }, { id: 8 }] });
  await push({ type: 'changed', ids: [99] });
  expect(store.asked, '防：存一条别的，开着的报告也跟着重要').toBe(1);
  store.now = report({ sources: [source(7, '改过的'), source(8)] });
  await push({ type: 'changed', ids: [7] });
  expect(feed.snapshot().items[0]!.lead).toBe('改过的');
});

test('正在写的隔一会儿看一眼；写好的那几块还是同一份，写完就不再问', async () => {
  const { store, feed, settle } = desk(report({ state: 'writing' }));
  feed.start();
  await settle();
  const first = feed.report()!;
  store.now = report({ state: 'writing', blocks: [...first.blocks, { kind: 'heading', text: '怎么折' }] });
  await vi.advanceTimersByTimeAsync(600);
  expect(feed.report()!.blocks).toHaveLength(2);
  expect(feed.report()!.blocks[0], '防：每半秒整篇重画，图跟着闪').toBe(first.blocks[0]);
  const was = feed.report();
  await vi.advanceTimersByTimeAsync(600);
  expect(feed.report(), '没变的不换').toBe(was);
  store.now = report();
  await vi.advanceTimersByTimeAsync(600);
  const { asked } = store;
  await vi.advanceTimersByTimeAsync(5000);
  expect([feed.report()!.state, store.asked - asked]).toEqual(['done', 0]);
});

test('换到别的页就不问了，回来马上有上回看到的；没有这一份了说得出为什么', async () => {
  const { store, feed, push, settle } = desk(report({ state: 'writing' }));
  feed.start();
  await settle();
  feed.stop();
  const { asked } = store;
  await vi.advanceTimersByTimeAsync(3000);
  expect([store.asked - asked, feed.report()?.title]).toEqual([0, '纸船怎么折']);
  store.now = null;
  feed.start();
  await push({ type: 'assistant' });
  expect(feed.report()).toBeNull();
  expect(feed.snapshot()).toMatchObject({ status: 'failed', message: '找不到这份报告' });
});
