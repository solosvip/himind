import { describe, expect, it, vi } from 'vitest';
import type { EntryList, EntryRow, Result } from '../../bridge';
import { createPages, type FetchEntries } from './entryPages';

const direction = { id: 'd0000000002', name: '提示词' } as EntryList['direction'];
const row = (id: string) => ({ id }) as EntryRow;
const ok = (value: Partial<EntryList>): Result<EntryList> => ({ ok: true, value: { direction, offset: 0, total: 0, rows: [], ...value } as EntryList });
const shell = () => {
  let listener: (event: { type: string }) => void = () => {};
  return { subscribe: ((next: typeof listener) => ((listener = next), () => {})) as never, emit: (type: string) => listener({ type }) };
};
const ids = (pages: ReturnType<typeof createPages>) => {
  const state = pages.get();
  return state.phase === 'ready' ? state.value.sections.map((one) => [one.name, one.rows.map((r) => r.id).join('')]) : state.phase;
};
/** 一组一组的假后台，一回给两条 */
const grouped = (held: Record<string, string[]>): FetchEntries => async (offset, group) => {
  const total = Object.values(held).flat().length;
  const groups = Object.entries(held).map(([name, list]) => ({ name, entries: list.length }));
  const list = group === undefined ? Object.values(held).flat() : held[group]!;
  return ok({ total: group === undefined ? total : list.length, groups, rows: list.slice(offset, offset + 2).map(row) });
};

describe('一个方向的条目一截截要', () => {
  it('分组的：头一回只要第一组的头一截，看到了再往下要（防打开就把几万条全要来）', async () => {
    const pages = createPages(shell(), grouped({ 写作: ['a', 'b', 'c'], 画图: ['d', 'e'] }), true);
    await vi.waitFor(() => expect(ids(pages)).toEqual([['写作', 'ab'], ['画图', '']]));
    pages.more();
    await vi.waitFor(() => expect(ids(pages)).toEqual([['写作', 'abc'], ['画图', '']]));
    pages.more();
    await vi.waitFor(() => expect(ids(pages)).toEqual([['写作', 'abc'], ['画图', 'de']]));
    expect(pages.get()).toMatchObject({ value: { complete: true } });
  });

  it('要下一截时前面多出了新的：重复的只留一份，没有新的就停（防同一条摆两张、防要个没完）', async () => {
    let calls = 0;
    const fetch: FetchEntries = async (offset) => {
      calls += 1;
      return ok({ total: 5, rows: (offset ? ['b'] : ['a', 'b']).map(row) });
    };
    const pages = createPages(shell(), fetch, false);
    await vi.waitFor(() => expect(ids(pages)).toEqual([[null, 'ab']]));
    pages.all();
    await vi.waitFor(() => expect(pages.get()).toMatchObject({ value: { complete: true } }));
    expect(ids(pages)).toEqual([[null, 'ab']]);
    expect(calls).toBe(2);
  });

  it('知识库变了：有人在看就照要过的条数重要一遍，要不到时留着手上的（防页面先空一下）', async () => {
    const held = { 全部: ['a', 'b', 'c'] };
    let down = false;
    const from = grouped(held);
    const host = shell();
    const pages = createPages(host, async (offset, group) => (down ? { ok: false, reason: 'offline', message: '断了' } : from(offset, group)), true);
    pages.subscribe(() => {});
    await vi.waitFor(() => expect(ids(pages)).toEqual([['全部', 'ab']]));
    pages.all();
    await vi.waitFor(() => expect(ids(pages)).toEqual([['全部', 'abc']]));
    held.全部 = ['z', 'a', 'b', 'c'];
    host.emit('kb');
    await vi.waitFor(() => expect(ids(pages)).toEqual([['全部', 'zabc']]));
    down = true;
    host.emit('kb');
    await new Promise((done) => setTimeout(done, 0));
    expect(ids(pages)).toEqual([['全部', 'zabc']]);
  });

  it('过了零点：有人在看就重要一遍', async () => {
    vi.resetModules();
    vi.useFakeTimers({ now: new Date(2026, 10, 10, 23, 59, 30) });
    const { createPages: create } = await import('./entryPages');
    const fetch = vi.fn<FetchEntries>(async () => ok({ total: 1, rows: [row('a')] }));
    create(shell(), fetch, false).subscribe(() => {});
    await vi.advanceTimersByTimeAsync(60_000);
    expect(fetch).toHaveBeenCalledTimes(2);
    vi.useRealTimers();
  });
});
