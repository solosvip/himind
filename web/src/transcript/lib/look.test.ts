import { expect, test } from 'vitest';
import samples from '../../../../app/Tests/Samples/WindowMessages.json';
import type { Transcript } from '../../bridge';
import { SEARCH_WORK } from '../../shared';
import { capLook, modelsLine, silentText, tidyLook } from './look';

const at = (state: Transcript['state'], more: Partial<Transcript> = {}): Transcript => ({ state, progress: 0, error: null, segments: [], tidied: null, tidying: null, models: null, translation: null, ...more });
const shown = (transcript: Transcript | null, name: string | null = null) => {
  const look = capLook(transcript, name);
  return [look.dot, look.label, look.why, look.act];
};

test('胶囊里写着到哪了（待定第 29 张，说法照 DESIGN.md「十五、界面文字」）：还没转、排着、在转、转好了、没转成（防：状态写在视频下面一行行蓝字，看不出转好的放在哪）', () => {
  expect(shown(null)).toEqual([null, '转写', null, 'start']);
  expect(shown(at('queued'))).toEqual(['waiting', '正在排队', '正在等待其他视频完成', null]);
  expect(shown(at('running', { progress: 0.34 }))).toEqual(['running', '正在转写 34%', null, null]);
  expect(shown(at('done'))).toEqual([null, '文字稿', null, 'open']);
  expect(shown(at('failed', { error: '原视频已不可访问' }))).toEqual(['failed', '转写失败 · 重试', '原视频已不可访问', 'retry']);
});

test('在转：一段还没转完不写 0%（防：短视频一直写「0%」像卡住了）', () => {
  expect(capLook(at('running'), null).label).toBe('正在转写');
});

test('没有声音的视频写明（Instagram这条线第 07 张）：几段里的一段带着是第几个（防：给一颗转一回败一回的「转写」）', () => {
  expect([silentText(null), silentText('视频 2')]).toEqual(['视频中没有声音', '视频 2 没有声音']);
});

test('一条里几个视频：前面写后台数的第几个，转好的就写「视频 2」（防：两颗胶囊分不出是哪个视频）', () => {
  expect(capLook(null, '视频 1').label).toBe('视频 1 · 转写');
  expect(capLook(at('running', { progress: 0.5 }), '视频 2').label).toBe('视频 2 · 正在转写 50%');
  expect(capLook(at('done'), '视频 2').label).toBe('视频 2');
});

test('开着「自动翻译」在翻（待定第 29 张）：胶囊写「正在翻译」、能展开看原文；没翻成的照转好了画，卡片里写「重试翻译」', () => {
  expect(shown(at('done', { translating: { state: 'running', error: null } }))).toEqual(['running', '正在翻译', null, 'open']);
  expect(shown(at('done', { translating: { state: 'queued', error: null } }))).toEqual(['waiting', '正在翻译', null, 'open']);
  expect(shown(at('done', { translating: { state: 'failed', error: '无法连接网络' } }))).toEqual([null, '文字稿', null, 'open']);
  expect(capLook(at('done', { translating: { state: 'running', error: null } }), '视频 2').label).toBe('视频 2 · 正在翻译');
  // 翻好一段说一回：写到百分之几
  const draftProgress = { done: 35, total: 100, pieces: 8, running: true };
  expect(capLook(at('done', { translating: { state: 'running', error: null }, draftProgress }), null).label).toBe('正在翻译 35%');
});

test('转好了在整理（第 05 张）：胶囊写「正在校对」、能展开看时间线；没整理成的照转好了画，原因在卡片里', () => {
  expect(shown(at('done', { tidying: { state: 'running', error: null } }))).toEqual(['running', '正在校对', null, 'open']);
  expect(shown(at('done', { tidying: { state: 'queued', error: null } }))).toEqual(['waiting', '正在校对', null, 'open']);
  expect(shown(at('done', { tidying: { state: 'failed', error: '无法连接网络' } }))).toEqual([null, '文字稿', null, 'open']);
});

test('接口断了、没连上原网站，放回去排着的（待定第 300 张）：写稍后自动做，鼠标停上去看为什么（防：写着「正在排队」，其实接口断着）', () => {
  const later = { state: 'queued' as const, error: '模型服务出错，稍后自动继续' };
  expect(shown(at('queued', { error: later.error }))).toEqual(['waiting', '稍后自动转写', later.error, null]);
  expect(shown(at('done', { tidying: later }))).toEqual(['waiting', '稍后自动校对', later.error, 'open']);
  expect(shown(at('done', { translating: later }))).toEqual(['waiting', '稍后自动翻译', later.error, 'open']);
  expect(tidyLook(later)).toEqual({ dot: 'waiting', label: '稍后自动校对', why: later.error });
});

test('卡片里整理稿那一页：排着、在整理、没整理成带原因', () => {
  expect(tidyLook({ state: 'queued', error: null })).toEqual({ dot: 'waiting', label: '正在排队校对', why: null });
  expect(tidyLook({ state: 'running', error: null })).toEqual({ dot: 'running', label: '正在校对', why: null });
  expect(tidyLook({ state: 'failed', error: '无法连接网络' })).toEqual({ dot: 'failed', label: '校对失败', why: '无法连接网络' });
});

test('本机模型先补装库（本地模型统一管理第 02 张）：画灰点「正在排队」，鼠标停上去看在更新库；没转成照旧说原因', () => {
  expect(shown(at('running', { updating: true }))).toEqual(['waiting', '正在排队', '正在更新本地语音识别的组件（himind 更新后首次使用时进行，仅需一次）', null]);
  expect(shown(at('failed', { updating: true, error: '本地语音识别的组件更新失败' }))).toEqual(['failed', '转写失败 · 重试', '本地语音识别的组件更新失败', 'retry']);
});

test('本机模型因为内存不够排着（本地模型统一管理第 03 张）：排着、在转都画灰点「正在排队」，写在等谁（防：写「正在转写」像卡住了）', () => {
  expect(shown(at('running', { waitingFor: '建立索引', progress: 0.5 }))).toEqual(['waiting', '正在排队', '正在等待建立索引完成（可用内存不足，无法同时运行）', null]);
  expect(shown(at('queued', { waitingFor: '建立索引' }))[0]).toBe('waiting');
  expect(shown(at('failed', { waitingFor: '建立索引', error: '无法连接网络' }))).toEqual(['failed', '转写失败 · 重试', '无法连接网络', 'retry']);
});

test('后台写的在等「搜索」和这里认的是同两个字（app/Tests/Samples/WindowMessages.json，后台那边是 TranscribeTests）：防一边改了，网页悄悄写成「等搜索做完」', () => {
  const blocker = (samples.transcripts[8] as { waiting_for?: string }).waiting_for;
  expect(blocker).toBe(SEARCH_WORK);
  expect(capLook(at('running', { waitingFor: blocker }), null).why).toBe('已暂停，搜索完成后自动继续');
});

test('卡片底下写谁转的、谁整理的、谁翻的（待定第 29 张）：记了哪个写哪个；以前转好的没记过不写（防：写出「转写：null」）', () => {
  expect(modelsLine({ transcribed: 'whisper-1', tidied: 'DeepSeek-V3', translated: 'Gemini 轻量' })).toBe('转写：whisper-1 · 校对：DeepSeek-V3 · 翻译：Gemini 轻量');
  expect(modelsLine({ transcribed: 'Qwen3-ASR 1.7B（本机）', tidied: null, translated: null })).toBe('转写：Qwen3-ASR 1.7B（本机）');
  expect(modelsLine({ transcribed: null, tidied: null, translated: null })).toBeNull();
  expect(modelsLine(null)).toBeNull();
});

test('平台字幕当的文字稿（YouTube这条线第 05 张）照记的写、不加「转写：」（防：写成「转写：YouTube 人工字幕」，像是 himind 转出来的）', () => {
  expect(modelsLine({ transcribed: 'YouTube 人工字幕（en）', tidied: 'DeepSeek-V3', translated: null })).toBe('YouTube 人工字幕（en） · 校对：DeepSeek-V3');
  expect(modelsLine({ transcribed: 'YouTube 自动字幕', tidied: null, translated: null })).toBe('YouTube 自动字幕');
  expect(modelsLine({ transcribed: '哔哩哔哩自动字幕', tidied: null, translated: null })).toBe('哔哩哔哩自动字幕');
});

test('没有字幕的 YouTube 视频先下视频下载工具（YouTube这条线第 08 张）：画成在做、写下到几成，还没下到的不写 0%（防：写成「正在排队」看不出在等什么）', () => {
  expect(shown(at('running', { waitingFor: '下载视频下载工具', progress: 0.42 }))).toEqual(['running', '正在下载视频下载工具 42%', '只需下载一次，下载完成后自动开始转写', null]);
  expect(capLook(at('queued', { waitingFor: '下载视频下载工具' }), null).label).toBe('正在下载视频下载工具');
  // 没下到本机的哔哩哔哩视频（哔哩哔哩这条线第 08 张）等的是同一样，叫法不一样
  expect(capLook(at('running', { waitingFor: '下载视频下载工具', progress: 0.7 }), null).label).toBe('正在下载视频下载工具 70%');
});
