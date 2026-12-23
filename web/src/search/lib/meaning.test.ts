// 搜索面板「搜什么」那一排（搜索第 07 张）：图片、视频的数和灰着、灰着时说的那几句话
import { expect, test } from 'vitest';
import { mediaHints, usableWhat, whatOptions } from './meaning';

const counts = (images: number, videos: number, waitingImages = 0, waitingVideos = 0) => ({ images, videos, waitingImages, waitingVideos });

test('图片、视频后面写能搜的几条，是 0 的灰着；还在数灰着不写数；没数成不灰着（防：后台一时没回，图片视频就再也选不了）；文字、全部一直能选', () => {
  expect(whatOptions(counts(12_400, 0))).toEqual([
    { value: '文字', label: '文字', disabled: false },
    { value: '图片', label: '图片 1.2万', disabled: false },
    { value: '视频', label: '视频 0', disabled: true },
    { value: '全部', label: '全部', disabled: false },
  ]);
  expect(whatOptions('counting').map((one) => one.disabled)).toEqual([false, true, true, false]);
  expect(whatOptions('failed').map((one) => [one.label, one.disabled])).toEqual([['文字', false], ['图片', false], ['视频', false], ['全部', false]]);
});

test('挑着的那种变成 0（换了范围）退回文字；还在数、没数成先不动', () => {
  expect(usableWhat('图片', counts(0, 3))).toBe('文字');
  expect(usableWhat('视频', counts(0, 3))).toBe('视频');
  expect(usableWhat('图片', 'counting')).toBe('图片');
  expect(usableWhat('图片', 'failed')).toBe('图片');
  expect(usableWhat('全部', counts(0, 0))).toBe('全部');
});

test('灰着时说为什么：图片、视频各算各的，本机有下好的还在算说「正在建立索引」（去「AI 功能」看进度），没有才说未下载（去「收集」开下载）', () => {
  expect(mediaHints(counts(0, 4))).toEqual([{ text: '未下载图片，无法搜索图片中的内容', action: '打开设置', tab: '收集' }]);
  expect(mediaHints(counts(4, 0)).map((one) => one.text)).toEqual(['未下载视频，无法搜索视频画面']);
  expect(mediaHints(counts(0, 0)).map((one) => one.text)).toEqual(['未下载图片、视频，无法搜索其中的内容']);
  // 防：刚装上新版、图下好了还没算，面板却叫人去开下载
  expect(mediaHints(counts(0, 0, 1200, 30))).toEqual([{ text: '图片、视频正在建立索引，完成后即可搜索', action: '查看', tab: 'AI 功能' }]);
  // 防：只下图片的人，图片在算时面板说「视频算好了才搜得到」，其实一个视频都没下
  expect(mediaHints(counts(0, 0, 1200, 0))).toEqual([
    { text: '图片正在建立索引，完成后即可搜索', action: '查看', tab: 'AI 功能' },
    { text: '未下载视频，无法搜索视频画面', action: '打开设置', tab: '收集' },
  ]);
  expect(mediaHints(counts(1, 1, 9, 9))).toEqual([]);
  expect(mediaHints('counting')).toEqual([]);
  expect(mediaHints('failed')).toEqual([]);
});
