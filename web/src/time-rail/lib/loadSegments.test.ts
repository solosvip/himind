// 向后台要时间轴的一段段：先问最早、最新那条什么时候存的，再照它定分界问每段几条（后台按存的时间数，不把整张列表读出来）
import { expect, test } from 'vitest';
import type { Counts, Result, Shell } from '../../bridge';
import { loadSegments } from './loadSegments';

const now = new Date(2026, 10, 11, 9);

function shellWith(answer: (edges: Date[]) => Result<Counts>) {
  const asked: Array<{ source?: string; edges: Date[] }> = [];
  const shell = {
    counts: async (query: { source?: string; edges: Date[] }) => {
      asked.push(query);
      return answer(query.edges);
    },
  } as unknown as Shell;
  return { shell, asked };
}

test('先问最早、最新，再按分界问每段几条，排成一段段（新的在前）', async () => {
  const { shell, asked } = shellWith((edges) =>
    edges.length === 0
      ? { ok: true, value: { total: 5, newest: new Date(2026, 10, 11, 8), oldest: new Date(2026, 8, 20), counts: [] } }
      : { ok: true, value: { total: 5, newest: null, oldest: null, counts: edges.slice(1).map((_, i) => (i === 0 ? 2 : i === edges.length - 2 ? 3 : 0)) } },
  );
  const segments = await loadSegments(shell, 'x', now);
  expect(asked[0]).toEqual({ source: 'x', edges: [] });
  expect(asked[1]!.source).toBe('x');
  expect(asked[1]!.edges[0]).toEqual(new Date(2026, 8, 1));
  expect(segments?.map((one) => [one.kind, one.count, one.first])).toEqual([
    ['day', 3, 0],
    ['month', 2, 3],
  ]);
});

test('一条都没有：没有段，不再问第二回', async () => {
  const { shell, asked } = shellWith(() => ({ ok: true, value: { total: 0, newest: null, oldest: null, counts: [] } }));
  expect(await loadSegments(shell, 'x', now)).toEqual([]);
  expect(asked).toHaveLength(1);
});

test('没要到：是 null（时间轴留着上次的，不变空）', async () => {
  const { shell } = shellWith(() => ({ ok: false, reason: 'offline', message: '无法连接后台' }));
  expect(await loadSegments(shell, 'x', now)).toBeNull();
});

test('看一个分类：两回都只数这个分类里的', async () => {
  // 防：分类那一页的时间轴数的是全部推文，段里的条数和列表对不上
  const { shell, asked } = shellWith((edges) =>
    edges.length === 0
      ? { ok: true, value: { total: 1, newest: new Date(2026, 10, 11, 8), oldest: new Date(2026, 10, 11, 8), counts: [] } }
      : { ok: true, value: { total: 1, newest: null, oldest: null, counts: edges.slice(1).map(() => 0) } },
  );
  await loadSegments(shell, 'x', now, { filter: 'starred', category: 3 });
  expect(asked.map((one) => (one as { category?: number; filter?: string }).category)).toEqual([3, 3]);
  expect(asked.map((one) => (one as { filter?: string }).filter)).toEqual(['starred', 'starred']);
});

test('看一个作者：两回都只数他的（后台按发布时间数，第 14 张工单）', async () => {
  // 防：作者页的时间轴数的是全部推文
  const { shell, asked } = shellWith((edges) =>
    edges.length === 0
      ? { ok: true, value: { total: 1, newest: new Date(2026, 10, 11, 8), oldest: new Date(2026, 10, 11, 8), counts: [] } }
      : { ok: true, value: { total: 1, newest: null, oldest: null, counts: edges.slice(1).map(() => 0) } },
  );
  await loadSegments(shell, 'x', now, { author: '9001' });
  expect(asked.map((one) => (one as { author?: string }).author)).toEqual(['9001', '9001']);
});
