// 撤销记录：⌘Z 和提示条上的「撤销」撤同一份，撤过的不再撤；后台记不住的跳过；没撤成的留着能再撤。
import { afterEach, expect, test, vi } from 'vitest';
import type { Result, Shell, Undone } from '../../bridge';
import { nameOf } from './nameOf';
import { dropUndo, forgetUndo, MAX_UNDO, recordUndo, subscribeUndone, undoCount, undoEntry, undoLatest } from './undoStack';

afterEach(forgetUndo);

/** 只会撤的外框：answers 里写着每个编号撤的时候回什么（没写的撤成，变回那一个编号） */
function shellWith(answers: Record<number, Result<Undone>> = {}) {
  const asked: number[] = [];
  const shell = {
    undo: async (id: number): Promise<Result<Undone>> => {
      asked.push(id);
      return answers[id] ?? { ok: true, value: { changed: [id * 10], categories: false } };
    },
  } as unknown as Shell;
  return { shell, asked };
}

const gone: Result<Undone> = { ok: false, reason: 'gone', message: '此操作已撤销' };

test('什么都没变（没有撤销编号）不记', () => {
  expect(recordUndo({ label: '标星「a」', items: [1], steps: [null] })).toBeNull();
  expect(undoCount()).toBe(0);
});

test('提示条撤过的 ⌘Z 不再撤，接着撤更早的一步', async () => {
  const { shell, asked } = shellWith();
  const star = recordUndo({ label: '标星「a」', items: [1], steps: [1] })!;
  const trash = recordUndo({ label: '移到废纸篓「a」', items: [1], steps: [2] })!;
  expect((await undoEntry(shell, trash))?.ok).toBe(true);
  // 防：提示条点了两下（或者点了又按 ⌘Z），同一步撤两回
  expect(await undoEntry(shell, trash)).toBeNull();
  const latest = await undoLatest(shell);
  expect(latest?.entry).toBe(star);
  expect(asked).toEqual([2, 1]);
  expect(await undoLatest(shell)).toBeNull();
});

test('几个编号算一步：倒着撤，变了的合在一起，撤完做挂着的事', async () => {
  const { shell, asked } = shellWith({ 5: { ok: true, value: { changed: [], categories: true } } });
  const after = vi.fn();
  const heard: Undone[] = [];
  const stop = subscribeUndone((undone) => heard.push(undone));
  const made = recordUndo({ label: '新建分类「写作」并放入', items: [7], steps: [5, 6], after })!;
  const outcome = await undoEntry(shell, made);
  stop();
  expect(asked).toEqual([6, 5]);
  expect(outcome).toEqual({ ok: true, entry: made, undone: { changed: [60], categories: true } });
  expect(heard).toEqual([{ changed: [60], categories: true }]);
  expect(after).toHaveBeenCalledOnce();
});

test('后台记不住了（重启过）：⌘Z 跳过这一步，撤更早的；提示条上撤它说清楚', async () => {
  const { shell } = shellWith({ 2: gone, 3: gone });
  const older = recordUndo({ label: '标星「a」', items: [1], steps: [1] })!;
  recordUndo({ label: '移到废纸篓「b」', items: [2], steps: [2] });
  const lost = recordUndo({ label: '移到废纸篓「c」', items: [3], steps: [3] })!;
  expect(await undoEntry(shell, lost)).toMatchObject({ ok: false, reason: 'gone' });
  expect((await undoLatest(shell))?.entry).toBe(older);
  expect(undoCount()).toBe(0);
});

test('没撤成（后台没开、名字被占了）：留在原处，还没撤的编号留着，改好了能再撤', async () => {
  const answers: Record<number, Result<Undone>> = { 8: { ok: false, reason: 'failed', message: '已有名为「写作」的分类' } };
  const { shell, asked } = shellWith(answers);
  const first = recordUndo({ label: '删除分类「写作」', items: [], steps: [8, 9] })!;
  recordUndo({ label: '标星「a」', items: [1], steps: [10] });
  const failed = await undoEntry(shell, first);
  expect(failed).toMatchObject({ ok: false, reason: 'failed', message: '已有名为「写作」的分类' });
  expect(undoCount()).toBe(2);
  // 防：没撤成的那一步被当成撤过了，再按 ⌘Z 跳过它
  delete answers[8];
  await undoLatest(shell);
  const again = await undoLatest(shell);
  expect(again?.ok).toBe(true);
  expect(asked).toEqual([9, 8, 10, 8]);
});

test(`最多记 ${MAX_UNDO} 步，再多从最早的扔`, async () => {
  const { shell, asked } = shellWith();
  const first = recordUndo({ label: '第 1 步', items: [], steps: [1] })!;
  for (let n = 2; n <= MAX_UNDO + 1; n += 1) recordUndo({ label: `第 ${n} 步`, items: [], steps: [n] });
  expect(undoCount()).toBe(MAX_UNDO);
  expect(await undoEntry(shell, first)).toBeNull();
  expect(asked).toEqual([]);
});

test('提示条里怎么叫：一条写正文第一句的前 12 个字，几条写几条', () => {
  expect(nameOf([{ lead: '这是一条很长很长很长的推文正文\n第二行' }])).toBe('「这是一条很长很长很长的推…」');
  expect(nameOf([{ lead: '短的' }])).toBe('「短的」');
  expect(nameOf([{ lead: 'a' }, { lead: 'b' }])).toBe(' 2 条');
});

test('自己会撤的（知识库的改动）没有编号也记；别处撤了的拿掉，不再撤它', async () => {
  const { shell, asked } = shellWith();
  const back = vi.fn(async (): Promise<Result<string>> => ({ ok: true, value: '之后改过的内容保持不变' }));
  const older = recordUndo({ label: '标星「a」', items: [1], steps: [1] })!;
  const own = recordUndo({ label: '改名为「手冲」', items: [], steps: [], back })!;
  expect(await undoLatest(shell)).toMatchObject({ ok: true, entry: own, note: '之后改过的内容保持不变' });
  const other = recordUndo({ label: '改名为「冲煮」', items: [], steps: [], back })!;
  dropUndo(other);
  expect((await undoLatest(shell))?.entry).toBe(older);
  expect(back).toHaveBeenCalledOnce();
  expect(asked).toEqual([1]);
});
