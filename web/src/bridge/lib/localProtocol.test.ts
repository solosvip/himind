// 本地模型、本地处理的格式（第 1 段第 34 张工单）：后台回的下载进度、处理队列网页读得懂；写得不对的整个不认（不画半截）。
// 后台那边（搜索第 04 张；处理队列、现在处理是第 06 张）照 app/Tests/Samples/WindowMessages.json 核对：几种样子读得懂，网页发的请求和样例一样。
import { expect, test } from 'vitest';
import samples from '../../../../app/Tests/Samples/WindowMessages.json';
import { parseLocal, parseProcessed } from './localProtocol';
import { createShell } from './shell';

const ok = {
  models: [
    { key: 'semantic', state: 'downloading', progress: 40, part: 1, on: false, error: null, running: false, bytes: 1084000000, memory: 6000000000, updating: false },
    { key: 'asr', state: 'ready', progress: 100, part: 0, on: true, error: null, running: true, bytes: 1500000000, memory: 4500000000, updating: false },
  ],
  queue: { done: 18240, total: 52000, running: false, finishing: false, awake: false, mode: 'night', from: '23:00', to: '08:00', plug: true, slow: false, per_item: null },
};

test('两个模型下到哪一步、开没开，处理队列做到哪、什么时候做；一条几秒没写是 null', () => {
  const { per_item: _, ...domain } = ok.queue;
  expect(parseLocal(ok)).toEqual({ ...ok, queue: { ...domain, perItem: null } });
  expect(parseLocal({ ...ok, queue: domain })?.queue?.perItem).toBeNull();
  expect(parseLocal({ ...ok, queue: { ...ok.queue, per_item: 2.5 } })?.queue?.perItem).toBe(2.5);
  // 防：照驼峰写的读成一条几秒（后台写的是 per_item，读 perItem 就永远是 null，剩余时间一直写不出来）
  expect(parseLocal({ ...ok, queue: { ...ok.queue, perItem: 2.5 } })?.queue?.perItem).toBeNull();
});

test('写得不对的不认：不认识的模型、进度过了 100、做完的比一共的多、钟点不像钟点、处理时间不是那三种', () => {
  // 防：进度条画出框、「还剩 -3 条」
  expect(parseLocal({ ...ok, models: [{ ...ok.models[0], key: 'ocr' }] })).toBeNull();
  expect(parseLocal({ ...ok, models: [{ ...ok.models[0], progress: 120 }] })).toBeNull();
  expect(parseLocal({ ...ok, queue: { ...ok.queue, done: 60000 } })).toBeNull();
  expect(parseLocal({ ...ok, queue: { ...ok.queue, from: '23点' } })).toBeNull();
  // 待定第 63 张：没写在不在算、拦没拦着睡眠，不认（防：没拦着却写「电脑不会睡眠」）
  expect(parseLocal({ ...ok, queue: { ...ok.queue, finishing: undefined } })).toBeNull();
  expect(parseLocal({ ...ok, queue: { ...ok.queue, awake: undefined } })).toBeNull();
  expect(parseLocal({ ...ok, queue: { ...ok.queue, mode: 'always' } })).toBeNull();
  expect(parseLocal({ ...ok, queue: { ...ok.queue, per_item: -1 } })).toBeNull();
  // 搜索第 04 张：没写在不在内存、占多大，没下成的原因不是字，都不认
  expect(parseLocal({ ...ok, models: [{ ...ok.models[0], running: undefined }] })).toBeNull();
  expect(parseLocal({ ...ok, models: [{ ...ok.models[0], bytes: -1 }] })).toBeNull();
  // 本地模型统一管理第 03 张：没写约占多少内存、在等谁写的不是字，都不认
  expect(parseLocal({ ...ok, models: [{ ...ok.models[0], memory: undefined }] })).toBeNull();
  expect(parseLocal({ ...ok, queue: { ...ok.queue, waiting_for: 3 } })).toBeNull();
  expect(parseLocal({ ...ok, models: [{ ...ok.models[0], state: 'failed', error: 3 }] })).toBeNull();
  // 本地模型统一管理第 02 张：没写在不在补装库，不认（防：补装时照「正在下载」写，用户以为模型要重下）
  expect(parseLocal({ ...ok, models: [{ ...ok.models[0], updating: undefined }] })).toBeNull();
  expect(parseLocal({ ...ok, models: [{ ...ok.models[0], updating: 1 }] })).toBeNull();
  // 待定第 25 张：这一步的进度写错了不认（防：写成「200 MB / 约 100 MB」）
  expect(parseLocal({ ...ok, models: [{ ...ok.models[0], current: { done: 200, total: 100 } }] })).toBeNull();
  expect(parseLocal({ ...ok, models: [{ ...ok.models[0], current: { done: 1, total: 100, speed: -1 } }] })).toBeNull();
});

test('后台的几种样子读得懂（搜索第 04 张）：没下、在下、暂停、没下成带原因、下好了在内存里；两行（语义搜索、本地语音识别，视频转文字第 03 张）；处理队列（第 06 张）做到哪、一条几秒；现在处理排上几条', () => {
  const states = (samples.localModelStates as unknown[]).map((one) => parseLocal({ models: [one] })?.models[0]);
  expect(states.map((one) => one?.state)).toEqual(['none', 'downloading', 'paused', 'failed', 'ready', 'downloading']);
  // 本地模型统一管理第 02 张：升级以后照新的版本单补装库，在装库那一步
  expect(states.map((one) => one?.updating)).toEqual([false, false, false, false, false, true]);
  expect(states[5]).toMatchObject({ part: 1, progress: 12 });
  // 待定第 25 张：正在做的这一步自己下了多少、每秒多少；量得还不够久没写速度是 null；别的样子没有这一项
  expect(states[1]!.current).toEqual({ done: 898000000, total: 4300000000, speed: 62000000 });
  expect(states.filter((one) => one?.current).length).toBe(1);
  expect(parseLocal(samples.localModels)!.models[1]!.current).toEqual({ done: 52000000, total: 2500000000, speed: null });
  expect(states[3]).toMatchObject({ error: '未能安装 Python（已尝试全部 2 个下载源）：error: Failed to install cpython-3.12', progress: 2, part: 0 });
  expect(states[0]!.error).toBeNull();
  expect(states[4]).toMatchObject({ on: true, running: true, bytes: 5371000000 });
  expect(parseLocal(samples.localModels)).toEqual({
    models: [expect.objectContaining({ key: 'semantic', state: 'ready' }), expect.objectContaining({ key: 'asr', state: 'downloading', progress: 40 }),
      expect.objectContaining({ key: 'pictures', state: 'ready', running: true })],
    queue: { done: 18240, total: 52000, running: true, finishing: false, awake: true, mode: 'night', from: '23:00', to: '08:00', plug: true, slow: false, perItem: 1.5, waitingFor: '转写' },
    // 待定第 303 张：语义搜索用着本机那个
    meaning: {},
  });
  expect(parseLocal(samples.localModels)!.models.map((one) => one.memory)).toEqual([6000000000, 4500000000, 1200000000]);
  // 本地模型统一管理第 03 张：内存不够两个本地模型一起跑时写着在等谁（不用等的没有这一项）
  expect(parseProcessed(samples.processed)).toEqual({ queued: 2, waitingFor: '转写' });
  expect(parseProcessed({ queued: 2 })).toEqual({ queued: 2 });
  expect(parseProcessed({ queued: -1 })).toBeNull();
});

test('语义搜索用着接口的向量模型（待定第 303 张）：写着是谁、停在哪、几点再来；写得不对的不认', () => {
  const online = samples.onlineVectors;
  expect(parseLocal(online)).toMatchObject({
    meaning: { online: '按意思找' },
    queue: { done: 240, total: 520, paused: true, held: '网络连接失败，稍后自动继续', stopped: '余额不足', until: new Date('2026-11-19T03:20:00Z') },
  });
  // 用不了的没有这一项（防：没选模型，搜到的那一页却多出「搜什么」）
  expect(parseLocal(ok)?.meaning).toBeUndefined();
  for (const wrong of [{ paused: 1 }, { held: 3 }, { stopped: '' }, { until: '明天' }]) {
    expect(parseLocal({ ...online, queue: { ...online.queue, ...wrong } })).toBeNull();
  }
  expect(parseLocal({ ...online, meaning: { online: '' } })).toBeNull();
  expect(parseLocal({ ...online, meaning: '按意思找' })).toBeNull();
});

test('网页发的读本地模型、点「下载」、关掉、本地处理「现在开始」、一条「现在处理」和样例一样', () => {
  const sent: unknown[] = [];
  const shell = createShell({ post: (message) => sent.push(message), listen: () => {} });
  const web = samples.webToShell;
  void shell.settings.local();
  expect({ ...(sent.at(-1) as object), id: web.requestLocalModels.id }).toEqual(web.requestLocalModels);
  void shell.settings.model('semantic', 'download');
  expect({ ...(sent.at(-1) as object), id: web.downloadSemantic.id }).toEqual(web.downloadSemantic);
  void shell.settings.model('semantic', 'off');
  expect({ ...(sent.at(-1) as object), id: web.turnSemanticOff.id }).toEqual(web.turnSemanticOff);
  void shell.settings.queue({ running: true });
  expect({ ...(sent.at(-1) as object), id: web.startLocalQueue.id }).toEqual(web.startLocalQueue);
  void shell.settings.process([1, 2]);
  expect({ ...(sent.at(-1) as object), id: web.processNow.id }).toEqual(web.processNow);
});
