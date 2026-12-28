// 按意思搜的结果（搜索第 05 张）：后台排好的一串一次装上、照它的顺序；第一次搜要加载模型时先写「正在准备语义搜索」再带 wait 问一回；
// 后台说哪几条变了只换这串里的（新存的不插进来，免得顺序乱跳）；说「全部重取」、断开又连上就重新搜一回。
import { expect, test, vi } from 'vitest';
import type { Item, SemanticResults } from '../../bridge';
import { showToast } from '../../parts';
import { createFeed } from './feeds';
import { ranked } from './itemsFeed';
import { fakeShell, ids, item } from './itemsFeedFake';
import { PREPARING, UPDATING } from './rankedFeed';

vi.mock('../../parts', async (original) => ({ ...(await original<typeof import('../../parts')>()), showToast: vi.fn() }));

const scope = { search: { q: ' 讲长记忆的 ' }, meaning: { comments: true, what: 'text' as const } };
const results = (items: Item[], preparing = false): { ok: true; value: SemanticResults } => ({
  ok: true,
  value: { preparing, items, hits: items.map((one) => ({ id: one.id, part: 'body' as const, text: one.lead, exact: false, media: null })) },
});

test('写了搜什么、又有字才按意思排；只有空格、没写搜什么的照旧按时间', () => {
  expect(ranked(scope)).toBe(true);
  expect(ranked({ search: { q: '  ' }, meaning: { comments: false, what: 'text' } })).toBe(false);
  expect(ranked({ search: { q: '词' } })).toBe(false);
});

test('一次装上后台排好的一串，照它的顺序（不按时间），废纸篓里的不出；问的时候字去掉两头空格、带着含评论', async () => {
  const line = fakeShell();
  const feed = createFeed(line.shell, 'x', scope);
  feed.start();
  await line.answer(results([item(2), item(9), { ...item(5), trashed: true }, item(4)]));
  expect(line.asked).toEqual([{ semantic: { source: 'x', category: undefined, author: undefined, search: { q: '讲长记忆的' }, comments: true, what: 'text' } }]);
  expect(ids(feed)).toEqual([2, 9, 4]);
  expect(feed.snapshot()).toMatchObject({ status: 'ready', start: 0, total: 3, counted: true });
});

test('最像的也说不准是不是：记着 near；重新搜一回有准的就去掉；一条够得上的都没有：记着查过几条', async () => {
  const line = fakeShell();
  const feed = createFeed(line.shell, 'x', scope);
  feed.start();
  await line.answer({ ok: true, value: { ...results([item(2), item(9)]).value, near: true } });
  expect(feed.snapshot()).toMatchObject({ near: true, total: 2 });
  line.say({ type: 'changed', ids: [2] });
  await line.answer({ ok: true, value: [{ ...item(2), starred: true }] });
  expect(feed.snapshot().near).toBe(true); // 防：标个星，那一句就没了
  line.say({ type: 'changed', ids: null });
  await line.answer(results([item(7)]));
  expect('near' in feed.snapshot()).toBe(false);
  line.say({ type: 'changed', ids: null });
  await line.answer({ ok: true, value: { ...results([]).value, looked: { items: 640, left: 46 } } });
  expect(feed.snapshot()).toMatchObject({ total: 0, looked: { items: 640, left: 46 } });
});

test('第一次搜要加载模型：先写「正在准备语义搜索」，马上带 wait 再问一回，好了直接换上结果', async () => {
  const line = fakeShell();
  const feed = createFeed(line.shell, 'x', scope);
  feed.start();
  await line.answer(results([], true));
  expect(feed.snapshot()).toMatchObject({ status: 'loading', message: PREPARING, items: [] });
  expect(line.asked[1]).toMatchObject({ semantic: { wait: true, comments: true } });
  await line.answer(results([item(3), item(8)]));
  expect(feed.snapshot().status).toBe('ready');
  expect(ids(feed)).toEqual([3, 8]);
});

test('升级以后头一回用要先补装库（本地模型统一管理第 02 张）：写「正在更新语义搜索要用的库」，带 wait 问；后台等一会儿还没补完照旧说在更新，接着问，补完换上结果（防：外框一个请求等太久超时，列表报错）', async () => {
  const line = fakeShell();
  const feed = createFeed(line.shell, 'x', scope);
  feed.start();
  const updating = { ok: true as const, value: { ...results([], true).value, updating: true as const } };
  await line.answer(updating);
  expect(feed.snapshot()).toMatchObject({ status: 'loading', message: UPDATING, items: [] });
  expect(line.asked[1]).toMatchObject({ semantic: { wait: true } });
  await line.answer(updating);
  expect(feed.snapshot()).toMatchObject({ status: 'loading', message: UPDATING });
  expect(line.asked[2]).toMatchObject({ semantic: { wait: true } });
  await line.answer(results([item(5)]));
  expect(ids(feed)).toEqual([5]);
  expect(line.asked).toHaveLength(3);
});

test('后台说哪几条变了：在这串里的按编号再要、原地换上，挪进废纸篓的拿掉；防：新存的插进来把排好的顺序打乱', async () => {
  const line = fakeShell();
  const feed = createFeed(line.shell, 'x', scope);
  feed.start();
  await line.answer(results([item(2), item(9), item(4)]));
  line.say({ type: 'changed', ids: [9, 4, 100] });
  await line.answer({ ok: true, value: [{ ...item(9), starred: true }, { ...item(4), trashed: true }] });
  expect(line.asked[1]).toEqual({ lookup: [9, 4] });
  expect(ids(feed)).toEqual([2, 9]);
  expect(feed.snapshot().items[1]?.starred).toBe(true);
  // 只有新存的：不问、不动
  line.say({ type: 'changed', ids: [101] });
  await line.answer({ ok: true, value: [] });
  expect(line.asked).toHaveLength(2);
});

test('搜图片：照搜什么问；每条命中的那张图、那一秒记下来（列表框那一格、详情跳到那里），标记、再要以后还在', async () => {
  const line = fakeShell();
  const feed = createFeed(line.shell, 'x', { ...scope, meaning: { comments: false, what: 'image' } });
  feed.start();
  const photo = { kind: 'image' as const, name: '2.webp', second: null, comment: false, tile: 1, thumb: null };
  const found = results([item(2), item(9)]);
  found.value.hits = [{ ...found.value.hits[0]!, media: photo }, { ...found.value.hits[1]!, media: null }];
  await line.answer(found);
  expect(line.asked[0]).toMatchObject({ semantic: { what: 'image', comments: false } });
  expect(feed.snapshot().hits?.get(2)).toEqual(photo);
  expect(feed.snapshot().hits?.has(9)).toBe(false);
  line.say({ type: 'changed', ids: [2] });
  await line.answer({ ok: true, value: [{ ...item(2), starred: true }] });
  // 防：图下好、标星以后按编号再要，框的那一格没了
  expect(feed.snapshot().hits?.get(2)).toEqual(photo);
});

test('后台说「全部重取」、断开又连上：重新搜一回；前一回回来晚了不换上', async () => {
  const line = fakeShell();
  const feed = createFeed(line.shell, 'x', scope);
  feed.start();
  await line.answer(results([item(2)]));
  line.say({ type: 'changed', ids: null });
  await line.answer(results([item(7), item(2)]));
  expect(ids(feed)).toEqual([7, 2]);
  line.say({ type: 'agent', online: false });
  line.say({ type: 'agent', online: true });
  await line.answer(results([item(6)]));
  expect(line.asked.filter((one) => 'semantic' in one)).toHaveLength(3);
  expect(ids(feed)).toEqual([6]);
});

test('没要到：写出为什么；后台连上了再搜一回', async () => {
  const line = fakeShell();
  const feed = createFeed(line.shell, 'x', scope);
  feed.start();
  await line.answer({ ok: false, reason: 'failed', message: '搜索结果读不懂' });
  expect(feed.snapshot()).toMatchObject({ status: 'failed', message: '搜索结果读不懂' });
  line.say({ type: 'agent', online: true });
  await line.answer(results([item(1)]));
  expect(feed.snapshot().status).toBe('ready');
});

test('详情开着的那条不在结果里（从别处跳过来的）：按编号要来放在 held 里', async () => {
  const line = fakeShell();
  const feed = createFeed(line.shell, 'x', scope);
  feed.start();
  feed.hold(50);
  await line.answer(results([item(2)]));
  expect(line.asked[1]).toEqual({ lookup: [50] });
  await line.answer({ ok: true, value: [item(50)] });
  expect(feed.snapshot().held?.id).toBe(50);
  expect(await feed.goTo(50)).toBe(false);
  expect(await feed.goTo(2)).toBe(true);
});

test('内存不够、后台的转文字为这一回搜索让了路（本地模型统一管理第 04 张）：弹一回提示条「转写先暂停，让搜索先用」；接着带 wait 问的那回没写就不再弹', async () => {
  vi.mocked(showToast).mockClear();
  const line = fakeShell();
  const feed = createFeed(line.shell, 'x', scope);
  feed.start();
  await line.answer({ ok: true, value: { ...results([], true).value, paused: '转写' } });
  expect(vi.mocked(showToast).mock.calls).toEqual([['可用内存不足，转写已暂停，搜索完成后自动继续', { icon: 'info' }]]);
  await line.answer(results([item(3)]));
  expect(ids(feed)).toEqual([3]);
  expect(vi.mocked(showToast)).toHaveBeenCalledTimes(1);
});
