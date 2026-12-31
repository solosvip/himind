import { afterEach, beforeEach, expect, test, vi } from 'vitest';
import type { PictureChoice, Prompt, PromptCategory, PromptList, Result, ShellEvent, WindowShell } from '../../bridge';
import { askConfirm, showToast } from '../../parts';
import { forgetUndo, undoCount, undoLatest } from '../../undo';
import { promptChanges } from './change';
import { promptData } from './promptData';
import { promptView } from './view';

const { shut } = vi.hoisted(() => ({ shut: vi.fn() }));
vi.mock('../../parts', async (load) => ({
  ...(await load<typeof import('../../parts')>()), showToast: vi.fn(() => ({ id: 0, close: shut })), askConfirm: vi.fn(),
}));

const category = (id: number, kind: PromptCategory['kind'], name: string, rest = false): PromptCategory => ({ id, kind, name, rest, own: false });
const FOOD = category(1, 'image', '食物'), POSTER = category(2, 'image', '海报'), REST = category(9, 'image', '其他', true), MOVES = category(12, 'video', '运镜');
const prompt = (id: number, over: Partial<Prompt> = {}): Prompt => ({
  id, kind: 'image', category: 1, filed: false, title: `第 ${id} 条`, line: null, text: '', foreign: false, chinese: null, translation: null, model: null,
  references: 0, slots: [], segments: [], media: [], item: id, source: 'x', author: '', handle: null, url: '', published: null,
  saved: new Date(Date.UTC(2026, 11, 28, 2, id)), starred: false, heard: null, collection: null, steps: [], trashed: null, ...over,
});

/** 假的外框：每样都回一个撤销编号；no 里写着的那几样不成。sent 是叫过什么 */
function shellWith(kept: Prompt[] = [prompt(1), prompt(2)]) {
  const sent: string[] = [], no = new Map<string, string>(), listeners = new Set<(event: ShellEvent) => void>();
  let step = 0;
  const say = <T>(name: string, value: T, ...rest: unknown[]): Promise<Result<T>> => {
    sent.push([name, ...rest].join(' '));
    const message = no.get(name);
    return Promise.resolve(message === undefined ? { ok: true, value } : { ok: false, reason: 'failed', message });
  };
  const undoable = (name: string, ...rest: unknown[]) => say(name, { value: [1], undo: ++step }, ...rest);
  const list: PromptList = { categories: [FOOD, POSTER, REST, MOVES], prompts: kept, coming: [], stopped: null, unset: false, manual: false, off: false };
  const prompts = {
    list: async () => ({ ok: true, value: list }),
    star: (id: number, on: boolean) => undoable('star', id, on), retitle: (id: number, title: string) => undoable('retitle', id, title),
    move: (id: number, to: number) => undoable('move', id, to), trash: (ids: number[], on: boolean) => undoable('trash', ids, on),
    purge: (which: number[] | 'all') => say('purge', [], which), renameCategory: (id: number, name: string) => say('rename', null, id, name),
    addCategory: (kind: PromptCategory['kind'], name: string) => say('add', { value: { ...category(31, kind, name), own: true }, undo: ++step }, kind, name),
    removeCategory: (id: number) => say('drop', { value: [1, 2], undo: ++step }, id),
    pictures: (id: number) => say('pictures', { choices: [], missing: 2 }, id), swap: (id: number, { url }: PictureChoice) => undoable('swap', id, url),
  };
  const undo = async (id: number) => (sent.push(`undo ${id}`), { ok: true, value: { changed: [], categories: false } });
  const subscribe = (listener: (event: ShellEvent) => void) => (listeners.add(listener), () => listeners.delete(listener));
  return { shell: { prompts, undo, subscribe, lookup: async () => ({ ok: true, value: [] }) } as unknown as WindowShell, sent, no };
}
async function ready(kept?: Prompt[]) {
  const made = shellWith(kept), data = promptData(made.shell), view = promptView(made.shell), folded: number[] = [];
  data.start();
  await new Promise((done) => setTimeout(done, 0));
  const changes = promptChanges(made.shell, async (id) => {
    folded.push(id);
    if (view.get().open === id) view.set({ open: null });
  });
  const one = (id: number) => [...data.get().prompts, ...data.get().trash].find((each) => each.id === id)!;
  return { ...made, data, view, folded, changes, one };
}
const said = () => vi.mocked(showToast).mock.calls.map(([text]) => text);
const buttons = () => vi.mocked(showToast).mock.calls.at(-1)?.[1]?.actions ?? [];
const press = (label: string) => buttons().find((one) => one.label === label)!.onClick();

beforeEach(() => vi.mocked(showToast).mockClear());
afterEach(forgetUndo);

test('标星、改题目当场就变，不另说；没改成的退回去、说为什么', async () => {
  const { changes, one, no } = await ready();
  const asking = changes.star(one(1));
  expect(one(1).starred).toBe(true);
  await asking;
  expect(await changes.retitle(one(1), '窗台上的纸船')).toBe(true);
  expect([one(1).title, said(), undoCount()]).toEqual(['窗台上的纸船', [], 2]);
  no.set('star', '找不到这条提示词，可能已被删除');
  await changes.star(one(1));
  expect([one(1).starred, said()]).toEqual([true, ['取消标星失败：找不到这条提示词，可能已被删除']]);
  no.set('retitle', '题目最多 60 个字');
  const again = vi.fn();
  expect(await changes.retitle(one(1), '别的', again)).toBe(false);
  expect(one(1).title).toBe('窗台上的纸船');
  press('接着改');
  expect(again).toHaveBeenCalledOnce();
});

test('移到废纸篓：开着的先收起来；撤销放回来，还打开着它（防：撤销了，刚才看的那条却没了）', async () => {
  const { changes, one, view, folded, data, sent, shell } = await ready();
  view.set({ open: 1 });
  await changes.remove(one(1));
  expect([folded, data.get().trash.map((each) => each.id), said()]).toEqual([[1], [1], ['已将「第 1 条」移到废纸篓']]);
  press('撤销');
  await vi.waitFor(() => expect(view.get().open).toBe(1));
  expect([one(1).trashed, sent.at(-1)]).toEqual([null, 'undo 1']);
  // 没开着的，撤销了也不替人打开
  view.set({ open: null });
  await changes.remove(one(2));
  await undoLatest(shell);
  expect([one(2).trashed, view.get().open]).toEqual([null, null]);
});

test('没移成：放回来，原来开着的还开着', async () => {
  const { changes, one, view, data, no } = await ready();
  no.set('trash', '资料库不可写');
  view.set({ open: 1 });
  await changes.remove(one(1));
  expect([data.get().trash, view.get().open, said(), undoCount()]).toEqual([[], 1, ['移到废纸篓失败：资料库不可写'], 0]);
});

test('整个合集移到废纸篓算一步，撤销一回全回来；没移成的一条不少（防：二十四条要撤二十四回）', async () => {
  const { changes, one, view, folded, data, sent, shell, no } = await ready([prompt(1), prompt(2), prompt(3)]);
  const bundle = { key: '甲', name: '二十四节气的画', prompts: [one(1), one(2)] };
  no.set('trash', '资料库不可写');
  await changes.removeBundle(bundle);
  expect([data.get().trash, undoCount(), said()]).toEqual([[], 0, ['移到废纸篓失败：资料库不可写']]);
  no.clear();
  // 里面有一条正开着：先收起来
  view.set({ open: 2 });
  await changes.removeBundle(bundle);
  expect([folded, data.get().prompts.map((each) => each.id), undoCount()]).toEqual([[2], [3], 1]);
  expect([said().at(-1), sent.at(-1)]).toEqual(['已将「二十四节气的画」的 2 条提示词移到废纸篓', 'trash 1,2 true']);
  await undoLatest(shell);
  expect(data.get().trash).toEqual([]);
});

test('废纸篓里的再删是彻底删除：先问，取消了什么都不做（防：手一滑就找不回来）', async () => {
  const { changes, one, sent } = await ready([prompt(1, { trashed: new Date() }), prompt(2, { trashed: new Date(), item: null })]);
  vi.mocked(askConfirm).mockResolvedValueOnce(false);
  await changes.remove(one(1));
  expect(sent).toEqual([]);
  expect(vi.mocked(askConfirm).mock.lastCall![0].detail).toContain('原收藏不受影响');
  vi.mocked(askConfirm).mockResolvedValueOnce(true);
  await changes.remove(one(2));
  expect([sent, undoCount()]).toEqual([['purge 2'], 0]);
  // 原收藏早没了的，不说它不受影响
  expect(vi.mocked(askConfirm).mock.lastCall![0].detail).not.toContain('原收藏');
});

test('换分类：同一类里的说去了哪一组；去了别的类的，眼前没有它了，带「查看」过去打开它', async () => {
  const { changes, one, view, folded } = await ready();
  await changes.move(one(1), POSTER);
  expect([one(1).category, said(), folded, buttons().map((each) => each.label)]).toEqual([2, ['已移到「海报」'], [], ['撤销']]);
  await changes.move(one(1), POSTER);
  expect(undoCount()).toBe(1);
  await changes.move(one(1), MOVES);
  expect([one(1).kind, said().at(-1), folded, buttons().map((each) => each.label)]).toEqual(['video', '已移到「视频 › 运镜」', [1], ['撤销', '查看']]);
  press('查看');
  expect(view.get()).toMatchObject({ kind: 'video', aim: { prompt: 1 } });
});

test('分了组的（二十条以上）放进一个分类，当场就去那一组：带「查看」；正开着的那条跟着走，不用带', async () => {
  const { changes, one, view } = await ready(Array.from({ length: 20 }, (_, n) => prompt(n + 1)));
  await changes.move(one(1), POSTER);
  expect([one(1).filed, one(2).filed, buttons().map((each) => each.label)]).toEqual([true, false, ['撤销', '查看']]);
  view.set({ open: 2 });
  await changes.move(one(2), POSTER);
  expect(buttons().map((each) => each.label)).toEqual(['撤销']);
  // 正搜着，是一整面，它还在原处
  view.narrow({ q: '第' });
  await changes.move(one(3), POSTER);
  expect(buttons().map((each) => each.label)).toEqual(['撤销']);
});

test('换图：换上了不另说，撤得回来；连着点两张的，前一张换完、墙上也换好了才发后一张（防：后点的先换上，撤一回退到的不是上一张）', async () => {
  const { changes, one, sent, shell, no } = await ready(), { list } = shell.prompts;
  vi.spyOn(shell.prompts, 'list').mockImplementation((ids) => (sent.push(`list ${ids}`), list(ids)));
  const put = (url: string) => changes.swap(one(1), { url, tile: null, film: false, bare: false, src: url, width: 4, height: 3, current: false }, '更换图片');
  expect(await Promise.all([put('甲'), put('乙')])).toEqual([true, true]);
  expect([sent, said(), undoCount()]).toEqual([['swap 1 甲', 'list 1', 'swap 1 乙', 'list 1'], [], 2]);
  // 换成了和原来一样的：没有可撤的
  vi.spyOn(shell.prompts, 'swap').mockResolvedValueOnce({ ok: true, value: { value: [], undo: null } });
  expect([await put('乙'), undoCount()]).toEqual([true, 2]);
  await undoLatest(shell);
  expect([sent.includes('undo 2'), undoCount()]).toEqual([true, 1]);
  no.set('swap', '原收藏中没有这张图，或者还没有下载');
  expect([await put('丙'), undoCount(), said().at(-1)]).toEqual([false, 1, '更换图片失败：原收藏中没有这张图，或者还没有下载']);
  // 前一张没换成，不挡着后面的
  no.clear();
  expect(await put('丁')).toBe(true);
});

test('能换成哪几张没要到：说在做什么、为什么（防：点了「添加图片」，小面板不开，也不知道怎么了）', async () => {
  const { changes, one, no } = await ready();
  expect([await changes.pictures(one(1), '更换图片'), said()]).toEqual([{ choices: [], missing: 2 }, []]);
  no.set('pictures', '原收藏已删除，没有可更换的图片');
  expect([await changes.pictures(one(2), '添加图片'), said()]).toEqual([null, ['添加图片失败：原收藏已删除，没有可更换的图片']]);
});

test('新建一个分类并放进去：算一步，撤销一回两样都退（防：退了一步，留下一个空分类）', async () => {
  const { changes, one, data, sent, shell } = await ready();
  expect(await changes.moveToNew(one(1), '水彩')).toBe(true);
  expect([one(1).category, data.get().categories.map((each) => each.name), undoCount()]).toEqual([31, ['食物', '海报', '运镜', '水彩', '其他'], 1]);
  await undoLatest(shell);
  expect(sent.slice(-2)).toEqual(['undo 2', 'undo 1']);
});

test('分类重名：说为什么，字还在，能接着改；删掉的说几条移到了「其他」', async () => {
  const { changes, one, data, no } = await ready();
  no.set('add', '已有名为「海报」的分类').set('rename', '已有名为「海报」的分类');
  const again = vi.fn();
  expect(await changes.moveToNew(one(1), '海报', again)).toBe(false);
  expect([said().at(-1), buttons()[0]!.label]).toEqual(['新建失败：已有名为「海报」的分类', '接着改']);
  // 点别处又存了一回，还是不成：换掉前一条
  shut.mockClear();
  await changes.moveToNew(one(1), '海报', again);
  expect(shut).toHaveBeenCalledOnce();
  expect(await changes.renameCategory(FOOD, '海报')).toBe(false);
  expect(data.get().categories[0]!.name).toBe('食物');
  await changes.removeCategory(FOOD);
  expect(said().at(-1)).toBe('已删除分类「食物」，其中 2 条移到「其他」');
});
