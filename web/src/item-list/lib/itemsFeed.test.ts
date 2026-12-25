// 列表的数据（第 1 段第 05 张工单起，第 09 张改成只装一段）：开起来装最新的一段，记着排第几、一共几条；
// 变了的都在这一段里就按编号再要这几条，有不在的就重装；没要到时留着上次的；新东西来了、后台重新连上了再要。
// 外框换成一个手动回话的假外框（只经桥的入口认得的 Shell）。
import { expect, test } from 'vitest';
import type { Item } from '../../bridge';
import { createTimeFeed, findItem, JUMP, MOVE, WINDOW } from './itemsFeed';
import { fakeShell, ids, item, newest, page } from './itemsFeedFake';

test('开起来装最新的一段，记着排第几、一共几条', async () => {
  const line = fakeShell();
  const feed = createTimeFeed(line.shell, 'x');
  expect(feed.snapshot().status).toBe('loading');
  feed.start();
  await line.answer(page([2, 1], 0, 40));
  expect(feed.snapshot()).toEqual({ items: [item(2), item(1)], start: 0, total: 40, counted: true, status: 'ready', held: null });
  expect(line.asked).toEqual([newest]);
});

test('变了的都在装着的这一段里：只按编号再要这几条，换在原来的位置；已经没有了的拿掉', async () => {
  const line = fakeShell();
  const feed = createTimeFeed(line.shell, 'x');
  feed.start();
  await line.answer(page([3, 2, 1], 0, 40));
  line.say({ type: 'changed', ids: [2, 3] });
  await line.answer({ ok: true, value: [item(2, '重新抓取后的全文')] });
  // 防：图片下好一张就把整段几千条重要一遍
  expect(line.asked[1]).toEqual({ lookup: [2, 3] });
  expect(feed.snapshot().items.map((one) => one.lead)).toEqual(['重新抓取后的全文', '第 1 条']);
  expect(feed.snapshot().total).toBe(39);
});

test('有不在这一段里的（新存的）：在最上面就重装最新的一段', async () => {
  const line = fakeShell();
  const feed = createTimeFeed(line.shell, 'x');
  feed.start();
  await line.answer(page([2, 1]));
  line.say({ type: 'changed', ids: [3] });
  await line.answer(page([3, 2, 1]));
  expect(line.asked).toEqual([newest, newest]);
  expect(ids(feed)).toEqual([3, 2, 1]);
  expect(feed.snapshot().total).toBe(3);
});

test('不在最上面时重装：以这一段中间那条为中心；那条没有了就回到最新的', async () => {
  const line = fakeShell();
  const feed = createTimeFeed(line.shell, 'x');
  feed.start();
  await line.answer(page([30, 20, 10], 5, 40));
  line.say({ type: 'changed', ids: null });
  await line.answer({ ok: false, reason: 'gone', message: '此收藏不存在，可能已被删除' });
  await line.answer(page([50, 40]));
  expect(line.asked.slice(1)).toEqual([{ page: { source: 'x', limit: WINDOW, at: { around: 20 } } }, newest]);
  expect(ids(feed)).toEqual([50, 40]);
});

test('做的时候又来了变化：攒在一起，做完再做一次，不漏掉最新的那条', async () => {
  const line = fakeShell();
  const feed = createTimeFeed(line.shell, 'x');
  feed.start();
  line.say({ type: 'changed', ids: [2] });
  line.say({ type: 'changed', ids: [1] });
  await line.answer(page([1]));
  // 防：第一次还在路上时来的新东西被丢掉，列表少了最新那条
  await line.answer(page([2, 1]));
  expect(line.asked).toEqual([newest, newest]);
  expect(ids(feed)).toEqual([2, 1]);
});

test('后台没开：列表留着上次的；后台起来后自己再要', async () => {
  const line = fakeShell();
  const feed = createTimeFeed(line.shell, 'x');
  feed.start();
  await line.answer(page([1]));
  line.say({ type: 'changed', ids: null });
  await line.answer({ ok: false, reason: 'offline', message: '无法连接后台' });
  // 防：后台一关列表就变空
  expect(feed.snapshot()).toEqual({ items: [item(1)], start: 0, total: 1, counted: true, status: 'offline', message: '无法连接后台', held: null });
  line.say({ type: 'agent', online: true });
  await line.answer(page([3, 1]));
  expect(feed.snapshot().status).toBe('ready');
  expect(ids(feed)).toEqual([3, 1]);
});

test('按编号再要没要到：列表留着，说清楚', async () => {
  const line = fakeShell();
  const feed = createTimeFeed(line.shell, 'x');
  feed.start();
  await line.answer(page([1]));
  line.say({ type: 'changed', ids: [1] });
  await line.answer({ ok: false, reason: 'failed', message: '后台回了 500' });
  expect(feed.snapshot()).toMatchObject({ items: [item(1)], status: 'failed', message: '后台回了 500' });
});

test('外框断开后又连上：中间没要过，也全部重取一遍', async () => {
  const line = fakeShell();
  const feed = createTimeFeed(line.shell, 'x');
  feed.start();
  line.say({ type: 'agent', online: true });
  await line.answer(page([1]));
  line.say({ type: 'agent', online: false });
  expect(feed.snapshot().status).toBe('ready');
  // 防：外框又连上时只说「后台在」，列表停在断开前的样子，那会儿后台收的不出现
  line.say({ type: 'agent', online: true });
  await line.answer(page([2, 1]));
  expect(line.asked.length).toBe(2);
  expect(ids(feed)).toEqual([2, 1]);
});

test('后台本来就在，再说一遍「在」不重要', async () => {
  const line = fakeShell();
  const feed = createTimeFeed(line.shell, 'x');
  feed.start();
  await line.answer(page([]));
  line.say({ type: 'agent', online: true });
  line.say({ type: 'active', active: false });
  expect(line.asked.length).toBe(1);
});

test('停了就不再听外框的；开两次只订一次', () => {
  const line = fakeShell();
  const feed = createTimeFeed(line.shell, 'x');
  feed.start();
  feed.start();
  expect(line.listeners.size).toBe(1);
  feed.stop();
  expect(line.listeners.size).toBe(0);
});

// —— 往上往下接着装（第 09 张工单第二段）：编号越大越新，这一段从新到旧排

/** 从 high 往下数 count 条的编号（从新到旧） */
const run = (high: number, count: number) => Array.from({ length: count }, (_, k) => high - k);

/** 装好一整段：整张列表 10000 条，编号 10000（最新）到 1，这一段从第 start 条开始 */
async function loadedAt(start: number) {
  const line = fakeShell();
  const feed = createTimeFeed(line.shell, 'x');
  feed.start();
  await line.answer(page(run(10000 - start, WINDOW), start, 10000));
  return { line, feed };
}

test('看到离这一段的底不到 600 条：往下接着要 1000 条，上面卸掉 1000 条，记着这一段现在排第几', async () => {
  const { line, feed } = await loadedAt(0);
  // 这一段是 10000…7001；看到第 2500 条（编号 7500）
  feed.viewing(7500);
  expect(line.asked.at(-1)).toEqual({ page: { source: 'x', limit: MOVE, at: { before: 7001 } } });
  await line.answer(page(run(7000, MOVE), 3000, 10000));
  expect(feed.snapshot()).toMatchObject({ start: 1000, total: 10000, status: 'ready' });
  expect(feed.snapshot().items.length).toBe(WINDOW);
  expect(ids(feed)[0]).toBe(9000);
  expect(ids(feed).at(-1)).toBe(6001);
});

test('看到离这一段的顶不到 600 条、上面还有：往上接着要 1000 条，下面卸掉 1000 条', async () => {
  const { line, feed } = await loadedAt(2000);
  // 这一段是 8000…5001；看到编号 7700（这一段的第 300 条）
  feed.viewing(7700);
  expect(line.asked.at(-1)).toEqual({ page: { source: 'x', limit: MOVE, at: { after: 8000 } } });
  await line.answer(page(run(9000, MOVE), 1000, 10000));
  expect(feed.snapshot()).toMatchObject({ start: 1000, total: 10000 });
  expect(ids(feed)[0]).toBe(9000);
  expect(ids(feed).at(-1)).toBe(6001);
  expect(feed.snapshot().items.length).toBe(WINDOW);
});

test('看在这一段的中间、或者已经到整张列表的头和尾：不多要', async () => {
  const { line, feed } = await loadedAt(0);
  feed.viewing(8500);
  // 最上面那一段的顶：上面没有了
  feed.viewing(9990);
  expect(line.asked.length).toBe(1);
  const end = await loadedAt(10000 - WINDOW);
  // 最后一段的底：下面没有了
  end.feed.viewing(5);
  expect(end.line.asked.length).toBe(1);
});

test('接着装还在路上时又看到边上：只要一回；这一段挪过以后，按旧的边要的那回不做了', async () => {
  const { line, feed } = await loadedAt(0);
  feed.viewing(7500);
  feed.viewing(7400);
  // 防：滚动每一帧都要一回，一下多装几千条，或者装完又白装一回
  await line.answer(page(run(7000, MOVE), 3000, 10000));
  expect(line.asked.length).toBe(2);
});

test('接着装的回话到之前又滚回了另一头：要卸掉的那头里有眼下看到的那条，这一回不做', async () => {
  // 这一段是 10000…7001（最上面那一段）：往下接着要，回话压着时滚回第一条
  const top = await loadedAt(0);
  top.feed.viewing(7500);
  top.feed.viewing(10000);
  // 防：回话一到就卸掉上面 1000 条，眼前那条（编号 10000）跟着被卸掉，画面跳到别处
  await top.line.answer(page(run(7000, MOVE), 3000, 10000));
  expect(top.feed.snapshot().start).toBe(0);
  expect(ids(top.feed)[0]).toBe(10000);
  expect(ids(top.feed).length).toBe(WINDOW);

  // 反过来：这一段是 8000…5001，往上接着要，回话压着时滚到最底下那条
  const middle = await loadedAt(2000);
  middle.feed.viewing(7900);
  middle.feed.viewing(5001);
  await middle.line.answer(page(run(9000, MOVE), 1000, 10000));
  expect(middle.feed.snapshot().start).toBe(2000);
  expect(ids(middle.feed).at(-1)).toBe(5001);
  // 眼下看到的那条照样在这一段里，往下那头的边近了：接着往下要
  expect(middle.line.asked.at(-1)).toEqual({ page: { source: 'x', limit: MOVE, at: { before: 5001 } } });
});

test('接着装时边上那条刚删掉：以这一段中间那条为中心重装', async () => {
  // 这一段是 8000…5001，中间那条是 6500
  const { line, feed } = await loadedAt(2000);
  feed.viewing(5300);
  expect(line.asked.at(-1)).toEqual({ page: { source: 'x', limit: MOVE, at: { before: 5001 } } });
  await line.answer({ ok: false, reason: 'gone', message: '此收藏不存在，可能已被删除' });
  expect(line.asked.at(-1)).toEqual({ page: { source: 'x', limit: WINDOW, at: { around: 6500 } } });
});

test('开着详情的那条滑出这一段也留着；它变了只再要它一条，删掉了就不留了', async () => {
  const { line, feed } = await loadedAt(0);
  feed.hold(9999);
  expect(feed.snapshot().held).toEqual(item(9999));
  feed.viewing(7500);
  await line.answer(page(run(7000, MOVE), 3000, 10000));
  // 9999 已经卸掉了，开着的那条还在；详情照编号找得到它，这一段里的也找得到，哪里都没有的是 null
  expect(ids(feed)).not.toContain(9999);
  expect(feed.snapshot().held).toEqual(item(9999));
  expect(findItem(feed.snapshot(), 9999)).toEqual(item(9999));
  expect(findItem(feed.snapshot(), 8000)).toEqual(item(8000));
  expect(findItem(feed.snapshot(), 9998)).toBeNull();
  expect(findItem(feed.snapshot(), null)).toBeNull();
  line.say({ type: 'changed', ids: [9999] });
  // 防：开着的那条重新抓取一下，整段 3000 条重装一遍
  expect(line.asked.at(-1)).toEqual({ lookup: [9999] });
  await line.answer({ ok: true, value: [item(9999, '重新抓取后的全文')] });
  expect(feed.snapshot().held?.lead).toBe('重新抓取后的全文');
  line.say({ type: 'changed', ids: [9999] });
  await line.answer({ ok: true, value: [] });
  expect(feed.snapshot().held).toBeNull();
});

test('开的那条不在装着的这一段里（回到以前开着的）：按编号把它要来留着', async () => {
  const { line, feed } = await loadedAt(5000);
  feed.hold(9999);
  expect(line.asked.at(-1)).toEqual({ lookup: [9999] });
  await line.answer({ ok: true, value: [item(9999)] });
  expect(feed.snapshot().held).toEqual(item(9999));
  feed.hold(null);
  expect(feed.snapshot().held).toBeNull();
});

test('要去的那条在装着的这一段里：直接说到了，不多要', async () => {
  const { line, feed } = await loadedAt(0);
  expect(await feed.goTo(9000)).toBe(true);
  expect(line.asked).toHaveLength(1);
});

test('要去的那条不在这一段里（↑↓ 从开着的那条接着走）：先装以它为中心的一小段（快），装好了说到了', async () => {
  const { line, feed } = await loadedAt(0);
  const going = feed.goTo(1000);
  expect(line.asked.at(-1)).toEqual({ page: { source: 'x', limit: JUMP, at: { around: 1000 } } });
  await line.answer(page(run(1025, JUMP), 8975, 10000));
  expect(await going).toBe(true);
  expect(feed.snapshot().start).toBe(8975);
  expect(ids(feed)).toContain(1000);
});

test('要去的那条已经删掉了：说没到，装着的这一段不动；回话到之前又要去别的，前一回说没到、装来的不换上', async () => {
  const { line, feed } = await loadedAt(0);
  const first = feed.goTo(1000);
  const second = feed.goTo(2000);
  await line.answer(page(run(1025, JUMP), 8975, 10000));
  // 防：一路按着 ↓、时间轴上拖着走时跳了好几回，前面几回装好了又把列表换回去
  expect(await first).toBe(false);
  expect(feed.snapshot().start).toBe(0);
  expect(line.asked.at(-1)).toEqual({ page: { source: 'x', limit: JUMP, at: { around: 2000 } } });
  await line.answer({ ok: false, reason: 'gone', message: '没有这一条' });
  expect(await second).toBe(false);
  expect(feed.snapshot()).toMatchObject({ start: 0, status: 'ready' });
});

test('要去的那条还在路上时又要去装着的这一段里的一条：前一回作废，说没到、装来的不换上', async () => {
  const { line, feed } = await loadedAt(0);
  const far = feed.goTo(1000);
  expect(await feed.goTo(8999)).toBe(true);
  await line.answer(page(run(1025, JUMP), 8975, 10000));
  // 防：按 ↓ 等着装、又点了眼前的一条，旧回话回来把列表换到第 9000 条附近去
  expect(await far).toBe(false);
  expect(feed.snapshot().start).toBe(0);
  expect(ids(feed)[0]).toBe(10000);
});

// 时间轴跳到一段（goToTime）：要那一刻之前存的最新那一条；第 n 条存在 n 秒
const second = (n: number) => new Date(n * 1000);

test('时间轴跳到一段：那一段的开头在装着的这一段里，直接说是哪一条，不多要', async () => {
  const { line, feed } = await loadedAt(0);
  expect(await feed.goToTime(second(9000.5))).toBe(9000);
  expect(line.asked).toHaveLength(1);
});

test('时间轴跳到一段：分不清开头在不在这一段里（这一段第一条就比那一刻早，上面还有），装那一刻往前的一小段', async () => {
  const { line, feed } = await loadedAt(2000);
  const going = feed.goToTime(second(8500));
  expect(line.asked.at(-1)).toEqual({ page: { source: 'x', limit: JUMP, at: { until: second(8500) } } });
  await line.answer(page(run(8499, JUMP), 1501, 10000));
  expect(await going).toBe(8499);
  expect(feed.snapshot()).toMatchObject({ start: 1501, status: 'ready' });
});

test('时间轴跳到一段：那一刻之前一条都没有了（刚删光），说没有，装着的这一段不变空', async () => {
  const { line, feed } = await loadedAt(0);
  const going = feed.goToTime(second(0));
  await line.answer(page([], 10000, 10000));
  // 防：装来一段空的换上，整个列表变成「尚无推文」
  expect(await going).toBeNull();
  expect(feed.snapshot()).toMatchObject({ start: 0, status: 'ready' });
  expect(ids(feed)).toHaveLength(WINDOW);
});

test('时间轴上拖着走：回话到之前又要去别的一段，前一回说没有、装来的不换上，只换最后要去的', async () => {
  const { line, feed } = await loadedAt(0);
  const first = feed.goToTime(second(3000));
  const again = feed.goToTime(second(3000));
  const last = feed.goToTime(second(2000));
  await line.answer(page(run(2999, JUMP), 7001, 10000));
  expect(await first).toBeNull();
  expect(await again).toBeNull();
  expect(feed.snapshot().start).toBe(0);
  expect(line.asked.at(-1)).toEqual({ page: { source: 'x', limit: JUMP, at: { until: second(2000) } } });
  await line.answer(page(run(1999, JUMP), 8001, 10000));
  expect(await last).toBe(1999);
  expect(feed.snapshot().start).toBe(8001);
});

test('时间轴跳到一段、还在路上时换了页（不去了）：回话回来也不换上，说没有；排着的也说没有', async () => {
  const { line, feed } = await loadedAt(2000);
  const going = feed.goToTime(second(8500));
  const queued = feed.goTo(4321);
  feed.cancel();
  await line.answer(page(run(8499, JUMP), 1501, 10000));
  // 防：去废纸篓那会儿装来的一小段换上了，回到列表时原来看到的地方没了（codex-2 审时间轴时复现）
  expect(await going).toBeNull();
  expect(await queued).toBe(false);
  expect(feed.snapshot().start).toBe(2000);
  expect(ids(feed)).toHaveLength(WINDOW);
});

test('看一个分类：要的每一段都带着这个分类；放进、移出分类那一下先改装着的（按钮一点就变色）', async () => {
  // 防：分类那一页列出全部推文；点了分类按钮要等后台回话才变色
  const line = fakeShell();
  const feed = createTimeFeed(line.shell, 'x', { category: 3 });
  feed.start();
  await line.answer(page([2, 1], 0, 2));
  expect(line.asked).toEqual([{ page: { source: 'x', limit: WINDOW, category: 3 } }]);
  feed.patch([2], { categories: [3, 5] });
  expect(feed.snapshot().items[0]!.categories).toEqual([3, 5]);
  // 移出这个分类的原地留着，不在眼皮底下突然少一行
  feed.patch([1], { categories: [] });
  expect(ids(feed)).toEqual([2, 1]);
});

test('看一个作者：要的每一段都带着这个作者；按发布时间排，时间轴跳到一刻也照发布时间找（第 14 张工单）', async () => {
  // 防：作者页列出全部推文；按保存时间排（作者页要看他什么时候发的）；时间轴跳到「10 月」落在照保存时间算的那一条
  const line = fakeShell();
  const feed = createTimeFeed(line.shell, 'x', { author: 'amu' });
  feed.start();
  // 第 1 条最早存、最晚发；第 2 条最晚存、最早发
  const posted = (id: number, at: number): Item => ({ ...item(id), authorId: 'amu', publishedAt: new Date(at * 1000) });
  await line.answer({ ok: true, value: { items: [posted(1, 300), posted(3, 200), posted(2, 100)], start: 0, total: 3 } });
  expect(line.asked).toEqual([{ page: { source: 'x', limit: WINDOW, author: 'amu' } }]);
  expect(await feed.goToTime(new Date(250_000))).toBe(3);
  expect(await feed.goToTime(new Date(150_000))).toBe(2);
  expect(line.asked).toHaveLength(1);
  // 标了以后重排（patch 不变顺序）：还是照发布时间
  feed.patch([2], { starred: true });
  expect(ids(feed)).toEqual([1, 3, 2]);
});

test('移到废纸篓的那一下（drop）：马上拿掉、一共几条跟着少；后台说它们变了只按编号问一下，不重装（第 15 张工单）', async () => {
  const line = fakeShell();
  const feed = createTimeFeed(line.shell, 'x');
  feed.start();
  await line.answer(page([3, 2, 1], 0, 40));
  feed.drop([2]);
  expect(ids(feed)).toEqual([3, 1]);
  expect(feed.snapshot().total).toBe(39);
  line.say({ type: 'changed', ids: [2] });
  await line.answer({ ok: true, value: [{ ...item(2), trashed: true }] });
  // 防：拿掉的那条被当成新来的，整段几千条重要一遍；或者一共几条又少一次
  expect(line.asked.at(-1)).toEqual({ lookup: [2] });
  expect(ids(feed)).toEqual([3, 1]);
  expect(feed.snapshot().total).toBe(39);
});

test('正在收起来的（leave）：后台说它不该在这里了也先留着，收完 drop 才拿掉；没做成、撤销了（stay）照常算', async () => {
  const line = fakeShell();
  const feed = createTimeFeed(line.shell, 'x');
  feed.start();
  await line.answer(page([3, 2, 1], 0, 40));
  feed.leave([2]);
  line.say({ type: 'changed', ids: [2] });
  await line.answer({ ok: true, value: [{ ...item(2), trashed: true }] });
  // 防：收到一半一下子没了，下面的往上跳
  expect(ids(feed)).toEqual([3, 2, 1]);
  expect(feed.snapshot().total).toBe(40);
  feed.drop([2]);
  expect(ids(feed)).toEqual([3, 1]);
  expect(feed.snapshot().total).toBe(39);
  // 不走了的：后台再说它不在这里，照常拿掉
  feed.leave([3]);
  feed.stay([3]);
  line.say({ type: 'changed', ids: [3] });
  await line.answer({ ok: true, value: [{ ...item(3), trashed: true }] });
  expect(ids(feed)).toEqual([1]);
});

test('撤销了移到废纸篓：拿掉过的又该在这里了，重装这一段，它回到原来的位置', async () => {
  const line = fakeShell();
  const feed = createTimeFeed(line.shell, 'x');
  feed.start();
  await line.answer(page([3, 2, 1], 0, 40));
  feed.drop([2]);
  line.say({ type: 'changed', ids: [2] });
  await line.answer({ ok: true, value: [item(2)] });
  expect(line.asked.at(-1)).toEqual(newest);
  await line.answer(page([3, 2, 1], 0, 40));
  expect(ids(feed)).toEqual([3, 2, 1]);
  expect(feed.snapshot().total).toBe(40);
});

test('撤销移到废纸篓时那一行正好收完：问后台的这会儿它被拿掉了，回话说它又该在这里，照样重装、它回来（待定第 121 张）', async () => {
  const line = fakeShell();
  const feed = createTimeFeed(line.shell, 'x');
  feed.start();
  await line.answer(page([3, 2, 1], 0, 40));
  // 移到废纸篓：先收起来（leave）；收着的时候按了撤销，后台说它变了，网页按编号问
  feed.leave([2]);
  line.say({ type: 'changed', ids: [2] });
  await Promise.resolve();
  expect(line.asked.at(-1)).toEqual({ lookup: [2] });
  // 还没回话，那一行收完了，拿掉（drop）
  feed.drop([2]);
  expect(ids(feed)).toEqual([3, 1]);
  // 回话说它不在废纸篓了：要重装这一段（防：照问之前那一段算，以为它还在列表里，最后少画一行，切走再回来才有）
  await line.answer({ ok: true, value: [item(2)] });
  expect(line.asked.at(-1)).toEqual(newest);
  await line.answer(page([3, 2, 1], 0, 40));
  expect(ids(feed)).toEqual([3, 2, 1]);
  expect(feed.snapshot().total).toBe(40);
});

test('废纸篓那一页：只要废纸篓里的；放回了的（在别处放回、撤销了移进来）拿掉', async () => {
  const line = fakeShell();
  const feed = createTimeFeed(line.shell, 'x', { trash: true });
  feed.start();
  expect(line.asked[0]).toEqual({ page: { source: 'x', trash: true, limit: WINDOW } });
  await line.answer({ ok: true, value: { items: [2, 1].map((id) => ({ ...item(id), trashed: true })), start: 0, total: 2 } });
  line.say({ type: 'changed', ids: [2] });
  await line.answer({ ok: true, value: [item(2)] });
  expect(ids(feed)).toEqual([1]);
  expect(feed.snapshot().total).toBe(1);
});

test('归档那一页开着一条时整张重装、里面一条都没有了：一共 0 条（防：开着的那条又减一次，标题旁边写成「-1」）', async () => {
  const line = fakeShell();
  const feed = createTimeFeed(line.shell, 'github', { trash: 'archived' });
  const kept = (id: number): Item => ({ ...item(id), trashed: true, archived: 'user' });
  feed.start();
  await line.answer({ ok: true, value: { items: [kept(2), kept(1)], start: 0, total: 2 } });
  feed.hold(2);
  line.say({ type: 'changed', ids: null });
  await line.answer(page([]));
  expect(line.asked.at(-1)).toEqual({ lookup: [2] });
  await line.answer({ ok: true, value: [item(2)] });
  expect(feed.snapshot()).toMatchObject({ items: [], total: 0, held: null });
});
