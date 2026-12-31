import { afterEach, expect, test, vi } from 'vitest';
import type { ComingPrompts, Item, Prompt, PromptList, Result, ShellEvent, WindowShell } from '../../bridge';
import { createPromptData } from './promptData';
import { createFinder } from './usePrompts';
import { createView } from './view';

const at = (minute: number) => new Date(Date.UTC(2026, 11, 28, 2, minute));
const prompt = (id: number, over: Partial<Prompt> = {}): Prompt => ({
  id, kind: 'image', category: 1, filed: false, title: `第 ${id} 条`, line: null, text: '', foreign: false, chinese: null, translation: null, model: null,
  references: 0, slots: [], segments: [], media: [], item: id, source: 'x', author: '', handle: null, url: '', published: null,
  saved: at(id), starred: false, heard: null, collection: null, steps: [], trashed: null, ...over,
});

/** 假的外框：存着的摆在 kept 里，tell 说一声变了 */
function shellWith(kept: Prompt[]) {
  const listeners = new Set<(event: ShellEvent) => void>(), asked: (readonly number[] | null)[] = [];
  const now = { kept, coming: [] as ComingPrompts[], online: true };
  const offline = { ok: false, reason: 'offline', message: '无法连接后台' } as const;
  const list = async (ids?: readonly number[]): Promise<Result<PromptList>> => {
    asked.push(ids ?? null);
    if (!now.online) return offline;
    const prompts = now.kept.filter((one) => !ids || ids.includes(one.id));
    const categories = [{ id: 1, kind: 'image' as const, name: '食物', rest: false, own: false }];
    return { ok: true, value: { categories, prompts, coming: now.coming, stopped: null, unset: false, manual: false, off: false } };
  };
  const lookup = vi.fn(async (ids: readonly number[]): Promise<Result<Item[]>> => ({
    ok: true, value: ids.map((id) => ({ id, media: id === 50 ? [{ kind: 'video', thumb: 'file:50', width: 16, height: 9 }] : [] }) as unknown as Item),
  }));
  const subscribe = (listener: (event: ShellEvent) => void) => {
    listeners.add(listener);
    return () => listeners.delete(listener);
  };
  const shell = { prompts: { list, retry: async () => offline }, subscribe, lookup } as unknown as WindowShell;
  return { shell, now, asked, lookup, tell: (event: ShellEvent) => [...listeners].forEach((one) => one(event)) };
}
const settled = () => new Promise((done) => setTimeout(done, 0));
const ids = (some: readonly Prompt[]) => some.map((one) => one.id);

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

test('正在来的几条照收藏里有什么猜是哪一类；有了封面的只问一回', async () => {
  const { shell, now, lookup, tell } = shellWith([]), data = createPromptData(shell);
  now.coming = [{ item: 50, phase: 'finding', problem: null }, { item: 51, phase: 'waiting', problem: null }];
  data.start();
  await settled();
  expect(data.get().coming.map((one) => [one.item, one.kind])).toEqual([[50, 'video'], [51, 'text']]);
  tell({ type: 'prompts', ids: [] });
  await settled();
  expect(lookup).toHaveBeenCalledTimes(1);
});

test('正在来的那条图下好了，封面跟着有；有了就不再问，别的收藏变了也不问（防：那一格一直是空的，直到整理完）', async () => {
  const { shell, now, asked, lookup, tell } = shellWith([]), data = createPromptData(shell);
  let thumb: string | null = null;
  const withCover = (id: number) => ({ id, media: [{ kind: 'image', thumb, width: 30, height: 20 }] }) as unknown as Item;
  lookup.mockImplementation(async (ids) => ({ ok: true, value: ids.map(withCover) }));
  now.coming = [{ item: 60, phase: 'downloading', problem: null }];
  data.start();
  await settled();
  const cover = () => data.get().coming[0]!.cover!.src;
  expect([cover(), lookup.mock.calls.length]).toEqual([null, 1]);
  tell({ type: 'changed', ids: [61] });
  await settled();
  expect(lookup).toHaveBeenCalledTimes(1);
  thumb = 'file:60';
  tell({ type: 'changed', ids: [60, 61] });
  await settled();
  expect([cover(), asked.at(-1)]).toEqual(['file:60', []]);
  tell({ type: 'changed', ids: [60] });
  tell({ type: 'prompts', ids: [] });
  await settled();
  expect(lookup).toHaveBeenCalledTimes(2);
});

test('废纸篓里的另成一份，后移进去的在前；放回来的回到原来的先后', async () => {
  const { shell, now, tell } = shellWith([prompt(3, { trashed: at(10) }), prompt(2), prompt(1, { trashed: at(20) })]), data = createPromptData(shell);
  data.start();
  await settled();
  expect([ids(data.get().prompts), ids(data.get().trash)]).toEqual([[2], [1, 3]]);
  now.kept = [prompt(3), prompt(2), prompt(1, { trashed: at(20) })];
  tell({ type: 'prompts', ids: [3] });
  await settled();
  expect([ids(data.get().prompts), ids(data.get().trash)]).toEqual([[3, 2], [1]]);
});

test('窗口里先改上：进了废纸篓的当场就走，改回去只退改过的那几样（防：退一次标星，把这期间改的题目也退了）', async () => {
  const { shell } = shellWith([prompt(2), prompt(1)]), data = createPromptData(shell);
  data.start();
  await settled();
  const back = data.patch(1, { trashed: at(9), starred: true });
  expect([ids(data.get().prompts), ids(data.get().trash)]).toEqual([[2], [1]]);
  data.patch(1, { title: '改过的' });
  back();
  expect(data.get().prompts[1]).toMatchObject({ id: 1, title: '改过的', starred: false, trashed: null });
});

test('要来的和手里的一模一样，还是手里那份：墙不用重排（防：正滑去一组，名单又说了一遍，滑到一半停住）', async () => {
  const { shell, now, tell } = shellWith([prompt(2), prompt(1)]), data = createPromptData(shell);
  data.start();
  await settled();
  const { prompts, trash, categories, coming } = data.get();
  now.kept = [prompt(2), prompt(1)];
  tell({ type: 'prompts', ids: [1, 77] });
  await settled();
  const again = data.get();
  expect([again.prompts === prompts, again.trash === trash, again.categories === categories, again.coming === coming]).toEqual([true, true, true, true]);
  now.kept = [prompt(2), prompt(1, { starred: true })];
  tell({ type: 'prompts', ids: [1] });
  await settled();
  expect([data.get().prompts === prompts, data.get().prompts[0] === prompts[0], data.get().prompts[1]!.starred]).toEqual([false, true, true]);
});

test('刚翻好的一条重新要来，要到了才回话；没连上也回（防：换过去看，那一下还是英文；没连上就一直转）', async () => {
  const { shell, now, asked } = shellWith([prompt(1, { foreign: true, text: 'a lamp' })]), data = createPromptData(shell);
  data.start();
  await settled();
  const chinese = { text: '一盏灯', slots: [], segments: [] };
  now.kept = [prompt(1, { foreign: true, text: 'a lamp', chinese })];
  await data.renew([1]);
  expect([asked.at(-1), data.get().prompts[0]!.chinese]).toEqual([[1], chinese]);
  now.online = false;
  await data.renew([1]);
  expect(data.get().prompts[0]!.chinese).toEqual(chinese);
});

test('挑出来的就是看着的那一份；中文里的字也搜得到；换看一条，别的几条还是原来那份（防：换一条，墙上几百格跟着重画）', () => {
  const find = createFinder(), view = createView(), chinese = { text: '一盏灯', slots: [], segments: [] };
  const prompts = [prompt(2, { text: 'rain' }), prompt(1, { foreign: true, text: 'a lamp', chinese })];
  const state = { ...createPromptData(shellWith([]).shell).get(), prompts };
  const before = find(state, view.get()).image;
  view.look(1, 'chinese');
  const after = find(state, view.get()).image;
  expect([after.map((one) => one.text), after[0] === before[0]]).toEqual([['rain', '一盏灯'], true]);
  view.look(1, 'original');
  view.narrow({ q: '灯' });
  expect(find(state, view.get()).image.map((one) => one.text)).toEqual(['一盏灯']);
});

test('在废纸篓里挑的是里面的；回到外面还是外面那一份（防：废纸篓里搜，搜出来外面的）', () => {
  const find = createFinder(), view = createView(), state = createPromptData(shellWith([]).shell).get();
  const both = { ...state, prompts: [prompt(4), prompt(3)], trash: [prompt(1, { trashed: at(30) }), prompt(2, { trashed: at(20) })] };
  view.toBin('image');
  expect(ids(find(both, view.get()).image)).toEqual([1, 2]);
  view.narrow({ q: '第 2' });
  expect(ids(find(both, view.get()).image)).toEqual([2]);
  view.go('image');
  expect(ids(find(both, view.get()).image)).toEqual([4, 3]);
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
