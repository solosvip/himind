// 本地模型那一行的第二行小字（第 1 段第 34 张工单）：在下时写正在下哪一样、百分之几（后台说了这一步的进度时写这一步的，待定第 25 张）；停着的写停在哪；没下成的写为什么（搜索第 04 张）；别的时候不写（界面写一句话有什么用）。
import { expect, test } from 'vitest';
import type { LocalModel } from '../../bridge';
import { downloadText, MODEL_COPY, modelDetails, modelStats } from './localModels';

const at = (model: Pick<LocalModel, 'key' | 'state' | 'progress' | 'part' | 'on'> & Partial<LocalModel>): LocalModel => ({ error: null, running: false, bytes: 0, memory: 6_000_000_000, updating: false, ...model });

test('升级以后照新的版本单补装库（本地模型统一管理第 02 张）：写正在更新库、模型不用重下，不写百分之几；暂停、没成也说是更新库（防：写「正在下载 PyTorch」「停在 0%」，以为几 GB 要重下）', () => {
  expect(downloadText(at({ key: 'semantic', state: 'downloading', progress: 2, part: 1, on: false, updating: true }))).toBe('正在更新组件 · 无需重新下载模型');
  expect(downloadText(at({ key: 'asr', state: 'paused', progress: 0, part: 1, on: false, updating: true }))).toBe('组件更新已暂停 · 无需重新下载模型');
  expect(downloadText(at({ key: 'asr', state: 'failed', progress: 0, part: 1, on: false, updating: true, error: '未能安装 MLX 和语音识别所需的库' }))).toBe(
    '组件更新失败：未能安装 MLX 和语音识别所需的库',
  );
});

test('在下：照后台说的第几样写名字；第几样超出了写最后一样', () => {
  expect(downloadText(at({ key: 'semantic', state: 'downloading', progress: 40, part: 1, on: false }))).toBe('正在下载 PyTorch 和模型所需的库 · 40%');
  expect(downloadText(at({ key: 'asr', state: 'downloading', progress: 30, part: 1, on: false }))).toBe('正在下载 MLX 和语音识别所需的库 · 30%');
  // 防：后台多数了一样时写成「正在下载 undefined」
  expect(downloadText(at({ key: 'asr', state: 'downloading', progress: 90, part: 3, on: false }))).toBe('正在下载 Qwen3-ASR 1.7B 模型 · 90%');
});

test('停着的写停在哪；没下成的写停在哪、为什么；没下、下完了不写', () => {
  expect(downloadText(at({ key: 'semantic', state: 'paused', progress: 12, part: 0, on: false }))).toBe('下载已暂停 · 12%');
  expect(downloadText(at({ key: 'semantic', state: 'failed', progress: 2, part: 0, on: false, error: '未能安装 Python（已尝试全部 2 个下载源）：无法连接网络' }))).toBe(
    '下载失败 · 2%：未能安装 Python（已尝试全部 2 个下载源）：无法连接网络',
  );
  expect(downloadText(at({ key: 'semantic', state: 'none', progress: 0, part: 0, on: false }))).toBeNull();
  expect(downloadText(at({ key: 'asr', state: 'ready', progress: 100, part: 0, on: true }))).toBeNull();
});

test('要下的几样加起来就是写出来的大小（行上「下载 5.4 GB」、了解更多里「需下载 5.4 GB」和详细信息里的几样对得上）', () => {
  for (const copy of Object.values(MODEL_COPY)) {
    const sum = copy.parts.reduce((total, [, size]) => total + parseFloat(size) / (size.endsWith('MB') ? 1000 : 1), 0);
    expect(`${sum.toFixed(1)} GB`).toBe(copy.size);
  }
});

test('了解更多的详细信息里写着模型放在资料库里（定稿：模型下到资料库，不在系统的资源库）', () => {
  expect(modelDetails({ key: 'semantic', memory: 6_000_000_000 })[0]).toEqual(['存放位置', expect.stringContaining('资料库')]);
});

test('了解更多里约占多少内存照后台给的写（防：后台改了说明里还写着旧的数），说清内存不够时依次运行', () => {
  const details = Object.fromEntries(modelDetails({ key: 'asr', memory: 4_500_000_000 }));
  expect(details['内存']).toMatch(/^识别时约占 4\.5 GB；/);
  expect(details['内存']).toContain('内存不足以同时运行两个本地模型时，依次运行');
  // 语义搜索删掉时连语义索引一起删（搜索第 05 张），写进「关闭和删除」
  expect(Object.fromEntries(modelDetails({ key: 'semantic', memory: 0 }))['关闭和删除']).toContain('语义索引一并删除');
});

test('了解更多的三个数字：还没下完写要下多大、约多久；下好了写占多大、干活时约占多少内存（防：下好了还写「需下载」）', () => {
  expect(modelStats({ key: 'semantic', state: 'none', memory: 6_000_000_000 })).toEqual([['5.4 GB', '需下载'], ['约 7 分钟', '下载用时'], ['本机运行', '内容不上传']]);
  expect(modelStats({ key: 'semantic', state: 'paused', memory: 6_000_000_000 })[0]).toEqual(['5.4 GB', '需下载']);
  expect(modelStats({ key: 'asr', state: 'ready', memory: 4_500_000_000 })).toEqual([['3.1 GB', '占用空间'], ['4.5 GB', '识别时内存'], ['本机运行', '音频不上传']]);
});

test('后台说了这一步自己的进度（待定第 25 张）：写这一步下了多少、约多大、每秒多少、剩余多久，不写总的百分之几（防：装 Python 那步网慢时一直写「1%」，看着像卡死）', () => {
  const step = (current: LocalModel['current']) => downloadText(at({ key: 'asr', state: 'downloading', progress: 1, part: 0, on: false, current }));
  expect(step({ done: 12_300_000, total: 100_000_000, speed: 60_000 })).toBe('正在下载 运行环境（Python，与语义搜索共用） · 12 MB / 约 100 MB · 60 KB/秒 · 剩余约 25 分钟');
  // 刚开始量不出速度：只写下了多少
  expect(step({ done: 0, total: 100_000_000, speed: null })).toBe('正在下载 运行环境（Python，与语义搜索共用） · 0 KB / 约 100 MB');
  // 一点没涨：照实写每秒 0，不估剩余多久
  expect(step({ done: 5_000_000, total: 100_000_000, speed: 0 })).toBe('正在下载 运行环境（Python，与语义搜索共用） · 5 MB / 约 100 MB · 0 KB/秒');
  // 快的：不到一分钟、几个小时
  expect(step({ done: 90_000_000, total: 100_000_000, speed: 60_000_000 })).toMatch(/· 60 MB\/秒 · 剩余不到 1 分钟$/);
  expect(step({ done: 0, total: 2_500_000_000, speed: 300_000 })).toMatch(/· 300 KB\/秒 · 剩余约 2\.3 小时$/);
});
