import { expect, test } from 'vitest';
import type { LocalQueue } from '../../bridge';
import { isStuck, percent, progressText, runButton, startedToast } from './queueState';

const queue = (some: Partial<LocalQueue>): LocalQueue => ({
  done: 0, total: 39, running: false, finishing: false, awake: false, mode: 'night', from: '23:00', to: '08:00', plug: true, slow: false, perItem: null, ...some,
});

test('都处理完了：写「全部处理完成」、按钮灰着（防：剩 0 条还写「约 1 小时」，「立即开始」是蓝的，2026-11-29 用户报的）', () => {
  const done = queue({ done: 39, perItem: 92 });
  expect(progressText(done)).toBe('全部处理完成');
  expect(percent(done)).toBe(100);
  expect(runButton(done)).toEqual({ label: '立即开始', can: false });
  expect(progressText(queue({ total: 0 }))).toBe('暂无需要处理的收藏');
  expect(runButton(queue({ total: 0 })).can).toBe(false);
});

test('还要多久：不足一小时写分钟，不足一分钟照实写；后台还没量过一条几秒就不写（防：一律写约 1 小时；照 1.4 秒估带视频的，差几十倍）', () => {
  expect(progressText(queue({ done: 18240, total: 52000, perItem: 3.6 }))).toBe('35% · 剩余 33,760 条，约 34 小时');
  expect(progressText(queue({ done: 29, perItem: 92 }))).toBe('74% · 剩余 10 条，约 15 分钟');
  expect(progressText(queue({ done: 38, perItem: 12 }))).toBe('97% · 剩余 1 条，不到 1 分钟');
  expect(progressText(queue({ done: 29 }))).toBe('74% · 剩余 10 条');
  expect(progressText(queue({ done: 51999, total: 52000 }))).toBe('99% · 剩余 1 条');
});

test('正在处理（新存的也算）：按钮是「暂停」，拦着电脑睡眠才说不会睡眠；点了暂停、手上那条还没算完照实说', () => {
  const busy = queue({ done: 38, running: true, awake: true });
  expect(runButton(busy)).toEqual({ label: '暂停', can: true });
  expect(progressText(busy)).toBe('97% · 剩余 1 条 · 正在处理，电脑不会睡眠');
  expect(progressText(queue({ done: 38, running: true }))).toBe('97% · 剩余 1 条 · 正在处理');
  const finishing = queue({ done: 38, finishing: true });
  expect(runButton(finishing)).toEqual({ label: '立即开始', can: true });
  expect(progressText(finishing)).toBe('97% · 剩余 1 条 · 处理完当前一条后暂停');
  expect(progressText(queue({ done: 38, running: true, waitingFor: '转写' }))).toBe('97% · 剩余 1 条 · 正在等待转写完成（可用内存不足，无法同时运行）');
});

test('找接口算的（待定第 303 张）：暂停了写「已暂停」；一时不通、停住了写原因和几点再来，按钮是「重试」，停住的那行是红字', () => {
  const at = new Date(2026, 11, 31, 11, 0), until = new Date(2026, 11, 31, 11, 20);
  expect(progressText(queue({ done: 38, paused: true }), at)).toBe('97% · 剩余 1 条 · 已暂停');
  expect(runButton(queue({ done: 38, paused: true }))).toEqual({ label: '立即开始', can: true });
  const held = queue({ done: 38, held: '网络连接失败，稍后自动继续', until });
  expect(progressText(held, at)).toBe('97% · 剩余 1 条 · 网络连接失败，11:20 自动继续');
  expect([runButton(held).label, isStuck(held)]).toEqual(['重试', false]);
  const stopped = queue({ done: 38, stopped: '余额不足', until });
  expect(progressText(stopped, at)).toBe('97% · 剩余 1 条 · 余额不足（11:20 自动重试）');
  expect([runButton(stopped).label, isStuck(stopped)]).toEqual(['重试', true]);
  // 都算完了：原因不用管
  expect([progressText(queue({ done: 39, stopped: '余额不足', until }), at), isStuck(queue({ done: 39, stopped: '余额不足' }))]).toEqual(['全部处理完成', false]);
});

test('点了以后照后台的回话说：真开始了才说开始（防：后台什么都没做，却弹「已开始处理，期间电脑不会睡眠」）', () => {
  expect(startedToast(true, queue({ done: 38, running: true, awake: true }))).toEqual({ text: '已开始处理，期间电脑不会睡眠，可关闭屏幕' });
  expect(startedToast(true, queue({ done: 39 }))).toEqual({ text: '全部处理完成', info: true });
  expect(startedToast(true, queue({ done: 38 }))).toBeNull();
  expect(startedToast(true, queue({ done: 38, running: true, waitingFor: '转写' }))).toEqual({ text: '可用内存不足，转写正在进行，建立索引已加入队列，稍后自动开始', info: true });
  expect(startedToast(false, queue({ done: 38 }))).toEqual({ text: '已暂停，下次从此处继续' });
  expect(startedToast(false, queue({ done: 38, finishing: true }))).toEqual({ text: '处理完当前一条后暂停，下次从此处继续' });
});
