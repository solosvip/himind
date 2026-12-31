// 每日检查那张单子的底子（助手第 09 张）：先问现在是哪一批再要它；看了新的一回换成新的一批，底子不换，页面不重来。
import { expect, test } from 'vitest';
import type { CheckSheet, EditBatch, ShellEvent } from '../../bridge';
import { createCheckFeed } from './checkFeed';

const sheet = (over: Partial<CheckSheet>): CheckSheet => ({ on: true, running: false, batch: null, left: 0, checkedAt: null, off: false, ...over });

function desk() {
  const store = { sheet: sheet({}), asked: [] as number[] }, listeners = new Set<(event: ShellEvent) => void>();
  const feed = createCheckFeed({
    subscribe: (listener: (event: ShellEvent) => void) => { listeners.add(listener); return () => void listeners.delete(listener); },
    lookup: async () => ({ ok: true, value: [] }),
    check: { sheet: async () => ({ ok: true, value: store.sheet }) },
    edits: { one: async (id: number) => (store.asked.push(id), { ok: true, value: { id, kind: 'check', state: 'done', rows: [] } as unknown as EditBatch }) },
  } as unknown as Parameters<typeof createCheckFeed>[0]);
  const settle = async () => { for (let at = 0; at < 80; at++) await Promise.resolve(); };
  return { store, feed, settle, push: async () => { listeners.forEach((tell) => tell({ type: 'assistant' } as ShellEvent)); await settle(); } };
}

test('一张都还没有的：不去要，页面照样打得开（防：一直转着，或者写「无法打开」）', async () => {
  const { store, feed, settle } = desk();
  feed.start();
  await settle();
  expect([store.asked, feed.batch(), feed.snapshot().status, feed.id]).toEqual([[], null, 'ready', 0]);
});

test('后台看了新的一回：换成新的那一批，还是同一个底子', async () => {
  const { store, feed, settle, push } = desk();
  store.sheet = sheet({ batch: 12, left: 2 });
  feed.start();
  await settle();
  expect([feed.id, feed.sheet.get()?.left]).toEqual([12, 2]);
  store.sheet = sheet({ batch: 15, left: 1 });
  await push();
  expect([feed.id, feed.batch()?.id, feed.sheet.get()?.left], '防：撤、改还照着旧的那一批去做').toEqual([15, 15, 1]);
});
