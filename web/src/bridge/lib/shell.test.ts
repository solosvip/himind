// 网页这边的外框（第 1 段第 05 张工单）：请求和回话对得上号、后台没开时说清楚、外框说的话转给订的人。
// 通道换成一个手动回话的假通道。
import { expect, test, vi } from 'vitest';
import { createShell, type ShellEvent, type Transport } from './shell';
import type { Outgoing } from './protocol';

function scripted() {
  const sent: Outgoing[] = [];
  let receive: (raw: unknown) => void = () => {};
  const transport: Transport = { post: (message) => sent.push(message), listen: (handler) => (receive = handler) };
  const requests = () => sent.filter((message) => message.type === 'request');
  return { transport, sent, requests, say: (raw: unknown) => receive(raw) };
}

const wireItem = { id: 1, source: 'x', url: 'https://x.com/a/status/1', author_handle: 'a', lead: '正文', saved_at: '2026-11-10T01:00:00Z', published_at: '2026-11-10T01:00:00Z' };

test('一开起来就说 ready', () => {
  const line = scripted();
  createShell(line.transport);
  expect(line.sent).toEqual([{ type: 'ready' }]);
});

test('两个请求同时在路上，回话按编号各回各的', async () => {
  const line = scripted();
  const shell = createShell(line.transport);
  const first = shell.page({ limit: 1 });
  const second = shell.page({ limit: 2 });
  const [a, b] = line.requests();
  // 防：后到先回时把回话交错给了别的请求
  line.say({ type: 'response', id: b?.id, status: 200, body: { items: [], start: 0, total: 1 } });
  line.say({ type: 'response', id: a?.id, status: 200, body: { items: [wireItem], start: 0, total: 1 } });
  expect(await first).toMatchObject({ ok: true, value: { items: [{ id: 1, authorHandle: 'a' }], start: 0, total: 1 } });
  expect(await second).toEqual({ ok: true, value: { items: [], start: 0, total: 1 } });
  expect(a).toMatchObject({ method: 'GET', path: '/v1/items?limit=1' });
});

test('一段从哪里取，照后台认的写法', () => {
  const line = scripted();
  const shell = createShell(line.transport);
  void shell.page({ source: 'x', limit: 3 });
  void shell.page({ limit: 3, at: { after: 7 } });
  void shell.page({ limit: 3, at: { around: 7 } });
  void shell.page({ limit: 3, at: { until: new Date(1_794_240_000_000) } });
  void shell.counts({ edges: [] });
  expect(line.requests().map((request) => request.type === 'request' && request.path)).toEqual([
    '/v1/items?source=x&limit=3',
    '/v1/items?limit=3&after=7',
    '/v1/items?limit=3&around=7',
    '/v1/items?limit=3&until=1794240000000',
    '/v1/items/counts',
  ]);
});

test('后台没开、回了错、格式对不上，各说各的', async () => {
  const line = scripted();
  const shell = createShell(line.transport);
  line.say({ type: 'agent', online: false });
  const answer = async (status: number, body: unknown) => {
    const pending = shell.page({ limit: 50, at: { around: 7 } });
    line.say({ type: 'response', id: line.requests().at(-1)?.id, status, body });
    return pending;
  };
  expect(await answer(0, { error: '无法连接后台' })).toEqual({ ok: false, reason: 'offline', message: '无法连接后台' });
  expect(await answer(403, { error: '外框不转这条路' })).toEqual({ ok: false, reason: 'failed', message: '外框不转这条路' });
  expect(await answer(500, null)).toEqual({ ok: false, reason: 'failed', message: '后台返回错误（500）' });
  expect(await answer(200, { items: [{ id: 1 }], start: 0, total: 1 })).toEqual({ ok: false, reason: 'failed', message: '无法读取后台返回的列表' });
  // 防：少了排第几、一共几条，长列表算错位置
  expect(await answer(200, { items: [wireItem] })).toEqual({ ok: false, reason: 'failed', message: '无法读取后台返回的列表' });
  // 位置用的那一条已经没有了：列表回到最新的
  expect(await answer(404, { error: '此收藏不存在，可能已被删除' })).toEqual({ ok: false, reason: 'gone', message: '此收藏不存在，可能已被删除' });
});

test('外框说的话转给订的人；后台在不在、窗口在不在前台，晚订的也先知道', () => {
  const line = scripted();
  const shell = createShell(line.transport);
  line.say({ type: 'active', active: true });
  line.say({ type: 'agent', online: false });
  const early: ShellEvent[] = [];
  shell.subscribe((event) => early.push(event));
  // 防：外框在网页订上之前就说了后台没开，提示一直不出来
  expect(early).toEqual([{ type: 'agent', online: false }, { type: 'active', active: true }]);

  line.say({ type: 'changed', ids: null });
  line.say({ type: 'agent', online: true });
  expect(early.slice(2)).toEqual([{ type: 'changed', ids: null }, { type: 'agent', online: true }]);

  const listener = vi.fn();
  const stop = shell.subscribe(listener);
  listener.mockClear();
  stop();
  line.say({ type: 'changed', ids: [3] });
  expect(listener).not.toHaveBeenCalled();
});

test('读不懂的、对不上号的回话不理', async () => {
  const line = scripted();
  const shell = createShell(line.transport);
  const listener = vi.fn();
  shell.subscribe(listener);
  line.say({ type: 'response', id: 999, status: 200, body: { items: [] } });
  line.say({ type: 'agent', online: 'yes' });
  line.say('乱码');
  expect(listener).not.toHaveBeenCalled();
});

test('外框叫网页打开哪一条：主界面还没来听时先记着，第一个来听的拿走，只办一回；不当成别的消息转给 subscribe', () => {
  const line = scripted();
  const shell = createShell(line.transport);
  const events: ShellEvent[] = [];
  shell.subscribe((event) => events.push(event));
  line.say({ type: 'show', source: 'wechat', item: 42 });
  expect(events).toEqual([]); // 防：别的订户也收到、各自理解一遍

  const first = vi.fn();
  shell.onShow(first);
  expect(first).toHaveBeenCalledExactlyOnceWith({ type: 'show', source: 'wechat', item: 42 }); // 防：himind 刚打开时点的，主界面一出来就丢了
  const later = vi.fn();
  const stop = shell.onShow(later);
  expect(later).not.toHaveBeenCalled(); // 防：以后重新挂上时又跳回那一条

  line.say({ type: 'show', source: 'x', item: 7 });
  expect(later).toHaveBeenCalledWith({ type: 'show', source: 'x', item: 7 }); // 有人听着：马上说
  stop();
  expect(first).toHaveBeenCalledTimes(2);
});
