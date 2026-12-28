import { afterEach, beforeEach, expect, test, vi } from 'vitest';
import type { ComingPrompts, Item, Prompt, PromptList, Result, ShellEvent, WindowShell } from '../../bridge';
import { showToast } from '../../parts';
import { createPromptData } from './promptData';
import { createFinder } from './usePrompts';
import { createView } from './view';

vi.mock('../../parts', async (load) => ({ ...(await load<typeof import('../../parts')>()), showToast: vi.fn() }));

const at = (minute: number) => new Date(Date.UTC(2026, 11, 28, 2, minute));
const prompt = (id: number, over: Partial<Prompt> = {}): Prompt => ({
  id, kind: 'image', category: 1, title: `第 ${id} 条`, line: null, text: '', translation: null, model: null, references: 0, slots: [], segments: [], media: [],
  item: id, source: 'x', author: '', handle: null, url: '', published: null, saved: at(id), starred: false, heard: null, ...over,
});

/** 假的外框：存着的摆在 kept 里，tell 说一声变了 */
function shellWith(kept: Prompt[]) {
  const listeners = new Set<(event: ShellEvent) => void>(), asked: (readonly number[] | null)[] = [];
  const now = { kept, coming: [] as ComingPrompts[], online: true, starred: true };
  const offline = { ok: false, reason: 'offline', message: '无法连接后台' } as const;
  const list = async (ids?: readonly number[]): Promise<Result<PromptList>> => {
    asked.push(ids ?? null);
    if (!now.online) return offline;
    const prompts = now.kept.filter((one) => !ids || ids.includes(one.id));
    return { ok: true, value: { categories: [{ id: 1, kind: 'image', name: '食物' }], prompts, coming: now.coming, stopped: null, unset: false, manual: false } };
  };
  const star = async (): Promise<Result<void>> => (now.starred ? { ok: true, value: undefined } : { ok: false, reason: 'failed', message: '这条提示词已不存在' });
  const lookup = vi.fn(async (ids: readonly number[]): Promise<Result<Item[]>> => ({
    ok: true, value: ids.map((id) => ({ id, media: id === 50 ? [{ kind: 'video', thumb: null, width: 16, height: 9 }] : [] }) as unknown as Item),
  }));
  const subscribe = (listener: (event: ShellEvent) => void) => {
    listeners.add(listener);
    return () => listeners.delete(listener);
  };
  const shell = { prompts: { list, star, retry: async () => offline }, subscribe, lookup } as unknown as WindowShell;
  return { shell, now, asked, lookup, tell: (event: ShellEvent) => [...listeners].forEach((one) => one(event)) };
}
const settled = () => new Promise((done) => setTimeout(done, 0));
const ids = (some: readonly Prompt[]) => some.map((one) => one.id);

beforeEach(() => vi.mocked(showToast).mockClear());
afterEach(() => vi.restoreAllMocks());

test('整份装一次；说哪几条变了就只再要那几条，删掉的跟着没了；新来的在前，一条收藏里的几条照原文先后', async () => {
  const { shell, now, asked, tell } = shellWith([prompt(3), prompt(2), prompt(1)]), data = createPromptData(shell);
  data.start();
  data.start();
  await settled();
  expect([asked, ids(data.get().prompts)]).toEqual([[null], [3, 2, 1]]);
  now.kept = [prompt(5, { item: 4, saved: at(4) }), prompt(4), prompt(3, { title: '改过的' }), prompt(1)];
  tell({ type: 'prompts', ids: [2, 3, 5, 4] });
  await settled();
  expect(asked.at(-1)).toEqual([2, 3, 5, 4]);
  expect(data.get().prompts.map((one) => one.title)).toEqual(['第 4 条', '第 5 条', '改过的', '第 1 条']);
});

test('那几条没要到：摆着的照旧，下回再问就整份要（防：漏了的那几条一直是旧的）', async () => {
  const { shell, now, asked, tell } = shellWith([prompt(2), prompt(1)]), data = createPromptData(shell);
  data.start();
  await settled();
  now.online = false;
  tell({ type: 'prompts', ids: [2] });
  await settled();
  expect([data.get().status, ids(data.get().prompts)]).toEqual(['ready', [2, 1]]);
  now.online = true;
  tell({ type: 'prompts', ids: [1] });
  await settled();
  expect(asked).toEqual([null, [2], null]);
});

test('后台重开、整库都变了才整份重要；收藏自己变了不用', async () => {
  const { shell, asked, tell } = shellWith([]), data = createPromptData(shell);
  data.start();
  await settled();
  tell({ type: 'changed', ids: [7] });
  await settled();
  expect(asked).toEqual([null]);
  tell({ type: 'changed', ids: null });
  tell({ type: 'agent', online: true } as ShellEvent);
  await settled();
  expect(asked.every((one) => one === null)).toBe(true);
  expect(asked.length).toBeGreaterThan(1);
});

test('没连上：头一回说连不上，装过的照旧摆着；连上了自己接着', async () => {
  const { shell, now, tell } = shellWith([prompt(1)]), data = createPromptData(shell);
  now.online = false;
  data.start();
  await settled();
  expect(data.get().status).toBe('offline');
  now.online = true;
  tell({ type: 'agent', online: true } as ShellEvent);
  await settled();
  expect([data.get().status, ids(data.get().prompts)]).toEqual(['ready', [1]]);
  now.online = false;
  tell({ type: 'prompts', ids: [1] });
  await settled();
  expect([data.get().status, ids(data.get().prompts)]).toEqual(['ready', [1]]);
});

test('正在来的几条照收藏里有什么猜是哪一类；同一条只问一回', async () => {
  const { shell, now, lookup, tell } = shellWith([]), data = createPromptData(shell);
  now.coming = [{ item: 50, phase: 'finding', problem: null }, { item: 51, phase: 'waiting', problem: null }];
  data.start();
  await settled();
  expect(data.get().coming.map((one) => [one.item, one.kind])).toEqual([[50, 'video'], [51, 'text']]);
  tell({ type: 'prompts', ids: [] });
  await settled();
  expect(lookup).toHaveBeenCalledTimes(1);
});

test('标星当场就亮；没成的退回去、说一声', async () => {
  const { shell, now } = shellWith([prompt(1)]), data = createPromptData(shell);
  data.start();
  await settled();
  const asking = data.star(1, true);
  expect(data.get().prompts[0]!.starred).toBe(true);
  await asking;
  now.starred = false;
  await data.star(1, false);
  expect(data.get().prompts[0]!.starred).toBe(true);
  expect(vi.mocked(showToast).mock.calls[0]?.[0]).toBe('这条提示词已不存在');
});

test('只看标星时取消了星的留在原处，换了搜的、筛的才走（防：点错一下，那张当场没了，找不回来）', () => {
  const find = createFinder(), view = createView();
  const state = { ...createPromptData(shellWith([]).shell).get(), prompts: [prompt(2, { starred: true }), prompt(1, { starred: true })] };
  view.narrow({ starred: true });
  expect(ids(find(state, view.get()).image)).toEqual([2, 1]);
  const less = { ...state, prompts: [prompt(2), prompt(1, { starred: true })] };
  expect(ids(find(less, view.get()).image)).toEqual([2, 1]);
  view.narrow({ q: '第' });
  expect(ids(find(less, view.get()).image)).toEqual([1]);
  // 什么都没变就是同一份：墙不用重排
  expect(find(less, view.get())).toBe(find(less, view.get()));
});
