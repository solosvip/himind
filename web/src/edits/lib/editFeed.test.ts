import { beforeEach, expect, test, vi } from 'vitest';
import type { Category, EditBatch, EditDone, EditPlace, EditRow, Item, Result, ShellEvent } from '../../bridge';

const toasts: string[] = [];
vi.mock('../../parts', async (load) => ({
  ...(await load<object>()),
  showToast: (text: string) => (toasts.push(text), { id: toasts.length, close: () => {} }),
}));
const { createEditFeed } = await import('./editFeed');
const { shelvesOf } = await import('./shelves');
const { stepIn } = await import('./stepIn');
const { draftsIn, keepNote, notes, typeNote, writeNote } = await import('./notes');

const cook: EditPlace = { id: 1, name: '做菜', up: null }, photo: EditPlace = { id: 2, name: '影像', up: null };
const shelf = (id: number, name: string, parent: number | null = null) => ({ id, name, parent, icon: null, source: null }) as unknown as Category;
const row = (id: number, item: number, change: Partial<EditRow> = {}): EditRow => ({
  ...{ id, kind: 'filed', state: 'done', item, place: null, from: [], to: [cook], options: [], on: false, text: null, was: null },
  ...{ known: null, prompt: null, quote: null, mine: false, why: null, note: null, ...change },
});
const batch = (rows: EditRow[], change: Partial<EditBatch> = {}): EditBatch => ({
  id: 3, kind: 'sort', title: '整理尚未归类的', state: 'done', problem: null, beganAt: new Date(0), total: 9, seen: 9, unsorted: 9,
  counts: new Map(), looked: null, rows, ...change,
});

function desk(first: EditBatch | null) {
  const store = { now: first, looked: [] as number[][], gone: new Set<number>(), leads: new Map<number, string>(), kept: [] as number[], offline: false };
  const listeners = new Set<(event: ShellEvent) => void>();
  const turn = async (state: EditRow['state'], rows?: readonly number[]): Promise<Result<EditDone>> => {
    if (store.offline) return { ok: false, reason: 'offline', message: '后台没开' };
    const hit = (one: EditRow) => (!rows || rows.includes(one.id)) && !store.kept.includes(one.id);
    store.now = { ...store.now!, rows: store.now!.rows.map((one) => (hit(one) ? { ...one, state } : one)) };
    return { ok: true, value: { batch: store.now, kept: store.kept } };
  };
  const shell = {
    subscribe: (listener: (event: ShellEvent) => void) => { listeners.add(listener); return () => void listeners.delete(listener); },
    lookup: async (ids: readonly number[]) => {
      store.looked.push([...ids]);
      return { ok: true, value: ids.filter((id) => !store.gone.has(id)).map((id) => ({ id, lead: store.leads.get(id) ?? `第 ${id} 条` }) as Item) };
    },
    edits: {
      one: async () => (store.now ? { ok: true, value: store.now } : { ok: false, reason: 'gone', message: '找不到这一批改动' }),
      undo: (_: number, rows?: readonly number[]) => turn('undone', rows),
      redo: (_: number, rows?: readonly number[]) => turn('done', rows),
    },
  } as unknown as Parameters<typeof createEditFeed>[0], feed = createEditFeed(shell, 3);
  const settle = async () => { for (let at = 0; at < 50; at++) await Promise.resolve(); };
  const push = async (event: ShellEvent) => { listeners.forEach((tell) => tell(event)); await settle(); };
  return { store, feed, push, settle };
}

beforeEach(() => void (toasts.length = 0));

test('正在归的：看完一趟推一声，只去要新说到的几条，和改动一起换上', async () => {
  const { store, feed, push, settle } = desk(batch([row(1, 11)], { state: 'running', seen: 1 }));
  feed.start();
  await settle();
  expect([feed.snapshot().items.map((one) => one.id), feed.live()]).toEqual([[11], true]);
  store.now = batch([row(1, 11), row(2, 12)]);
  await push({ type: 'assistant' } as ShellEvent);
  expect(store.looked, '防：每看完一趟，几百条收藏全部重要一遍').toEqual([[11], [12]]);
  expect(feed.snapshot().items.map((one) => one.id)).toEqual([11, 12]);
  expect(feed.live(), '归完了还照先来后到摆，不在眼前重排').toBe(true);
  feed.stop();
  expect(feed.live(), '离开了再来：照侧栏的先后排').toBe(false);
});

test('收藏变了只重要变的那几条；彻底删掉的不列，没有这一批的说得出来', async () => {
  const { store, feed, push, settle } = desk(batch([row(1, 11), row(2, 12)]));
  feed.start();
  await settle();
  store.leads.set(12, '改过的');
  store.gone.add(11);
  await push({ type: 'changed', ids: [11, 12, 99] } as ShellEvent);
  expect(store.looked.at(-1)).toEqual([11, 12]);
  expect(feed.snapshot().items.map((one) => one.lead)).toEqual(['改过的']);
  const none = desk(null);
  none.feed.start();
  await none.settle();
  expect([none.feed.batch(), none.feed.snapshot().status]).toEqual([null, 'failed']);
});

test('撤一处、整批撤、再改一次；后来又改过的不动，说一声；没连上也说', async () => {
  const { store, feed, settle } = desk(batch([row(1, 11), row(2, 12)]));
  feed.start();
  await settle();
  const states = () => feed.batch()!.rows.map((one) => one.state);
  await feed.undo([2]);
  expect([states(), toasts]).toEqual([['done', 'undone'], []]);
  await feed.redo();
  store.kept = [1];
  await feed.undo();
  expect([states(), toasts]).toEqual([['done', 'undone'], ['1 处后来又有改动，保持原样']]);
  store.offline = true;
  await feed.redo();
  expect(toasts.at(-1)).toBe('未能再改一次：无法连接后台');
});

test('照标注改好的几处：标注拿掉，记下是哪几处叫页面亮一下；字对不上的、没改到的还留着等再说', async () => {
  const { store, feed, push, settle } = desk(batch([row(1, 11), row(2, 12), row(3, 13)]));
  feed.start();
  await settle();
  for (const [id, text] of [[1, '放影像'], [2, '拿出来'], [3, '看不懂的话']] as const) {
    writeNote({ batch: 3, row: id, title: `第 ${id} 条`, was: null });
    typeNote(text);
  }
  keepNote();
  const redone = [row(1, 11, { to: [photo], note: '放影像' }), row(2, 12, { state: 'undone', note: '早先写的' }), row(3, 13)];
  store.now = batch(redone);
  await push({ type: 'assistant' } as ShellEvent);
  expect(draftsIn(3).map((one) => one.row), '防：没照着改的那几句跟着没了').toEqual([2, 3]);
  expect(feed.met.get()).toEqual([1]);
  feed.stop();
  expect([feed.met.get(), notes.get().writing]).toEqual([[], null]);
  notes.set({ drafts: [], writing: null });
});

test('换着看下一条：归过类的照这一格里露着的先后，点名改的照整张单子；到头了没有', async () => {
  const all = [shelf(2, '影像'), shelf(1, '做菜')], rows = [row(1, 11), row(2, 12, { to: [photo] }), row(3, 13), row(4, 14, { from: [photo], to: [cook] })];
  const sort = desk(batch(rows)), change = desk(batch(rows, { kind: 'change' }));
  for (const one of [sort, change]) {
    one.feed.start();
    await one.settle();
  }
  const step = (feed: typeof sort.feed, from: number, way: 1 | -1 = 1) => stepIn(feed, all, from, way)?.id ?? null;
  expect([step(sort.feed, 12), step(sort.feed, 11), step(sort.feed, 13)], '影像在侧栏里排前面').toEqual([11, 13, null]);
  expect([step(change.feed, 11), step(change.feed, 14), step(change.feed, 11, -1)]).toEqual([12, null, null]);
  sort.feed.view.set({ tab: 'wrong', open: new Set() });
  expect(step(sort.feed, 11), '开着的不在这一格里：从头一条看起').toBe(14);
});

test('分类后来改了名，照现在的写；没有了的照那时候的', () => {
  const { look, order } = shelvesOf([shelf(5, '户外'), shelf(2, '影视', 5)]);
  expect(look(photo)).toMatchObject({ name: '影视', up: '户外' });
  expect(look(cook)).toMatchObject({ name: '做菜', up: null });
  expect([order(photo), order(cook)]).toEqual([1, 2]);
});
