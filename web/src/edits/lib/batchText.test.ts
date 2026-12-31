import { describe, expect, test } from 'vitest';
import type { EditSummary, ShellEvent } from '../../bridge';
import { daysOf, nameOf, resultText } from './batchText';
import { createEditsData } from './editsData';

const now = new Date(2026, 10, 10, 21, 0);
const one = (change: Partial<EditSummary> = {}): EditSummary => ({
  id: 1, kind: 'sort', title: '整理尚未归类的', said: null, state: 'done', beganAt: now, done: 0, undone: 0, unsure: 0, ...change,
});

describe('列在一起的改动', () => {
  test('按哪天分开：今天、昨天、几月几日，不是今年的带年份；半夜前后的不混在一天', () => {
    const at = [[10, 10, 0, 1], [10, 9, 23, 59], [10, 9, 8, 0], [9, 2, 8, 0]].map(([month, day, hour, minute]) => new Date(2026, month!, day, hour, minute));
    const days = daysOf([...at, new Date(2025, 11, 31)].map((beganAt, id) => one({ id, beganAt })), now);
    expect(days.map(({ name, batches }) => [name, batches.map(({ id }) => id)])).toEqual([
      ['今天', [0]], ['昨天', [1, 2]], ['10月2日', [3]], ['2025年12月31日', [4]],
    ]);
  });

  test('改了几处、撤了几处、还有几处没选；没做完的先说一声；一处都没改成的也说（防：后面空着，看不出做完没有）', () => {
    const texts = [
      { done: 20, undone: 1 }, { done: 3, unsure: 4 }, { undone: 2 }, { state: 'stopped', done: 5 }, { state: 'failed' }, { unsure: 2 }, {},
    ] as Partial<EditSummary>[];
    expect(texts.map((change) => resultText(one(change)))).toEqual([
      '改了 20 处，撤销了 1 处', '改了 3 处 · 4 处待选', '撤销了 2 处', '已停止 · 改了 5 处', '未完成', '2 处待选', '没有改动',
    ]);
  });

  test('每日检查的几批在侧栏里带上哪天，别的写自己的名字', () => {
    expect([one({ kind: 'check', title: '每日检查' }), one()].map((had) => nameOf(had, now))).toEqual(['每日检查 · 11月10日', '整理尚未归类的']);
  });
});

test('名单：平时只要最近的，打开那一页才要全，以后都要全；没要到的说得出为什么，要到过的留着上回的', async () => {
  const asked: boolean[] = [], listeners: ((event: ShellEvent) => void)[] = [];
  let broken = true;
  const data = createEditsData({
    subscribe: (listener: (event: ShellEvent) => void) => { listeners.push(listener); return () => {}; },
    edits: {
      list: async (all: boolean) => {
        asked.push(all);
        if (broken) return { ok: false as const, reason: 'offline' as const, message: '后台没开' };
        return { ok: true as const, value: { batches: all ? [one(), one()] : [one()], total: 2 } };
      },
    } as never,
  });
  const settle = () => new Promise((done) => setTimeout(done));
  data.start();
  await settle();
  expect(data.get()).toMatchObject({ status: 'offline', message: '后台没开' });
  broken = false;
  listeners.forEach((tell) => tell({ type: 'agent', online: true } as ShellEvent));
  await settle();
  expect(data.get()).toMatchObject({ status: 'ready', message: null, batches: [{ id: 1 }], total: 2 });
  data.whole();
  data.whole();
  await settle();
  listeners.forEach((tell) => tell({ type: 'assistant' }));
  await settle();
  expect([asked, data.get().batches.length]).toEqual([[false, false, true, true], 2]);
  broken = true;
  listeners.forEach((tell) => tell({ type: 'assistant' }));
  await settle();
  expect(data.get(), '防：断一下，满满一页变成「无法连接」').toMatchObject({ status: 'ready', total: 2 });
});
