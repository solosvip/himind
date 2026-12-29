import { expect, test } from 'vitest';
import type { PictureChoice, Prompt, PromptMedium } from '../../bridge';
import { choiceNames, markOf, swapName, swapNote } from './swapWords';

const choice = (url: string, over: Partial<PictureChoice> = {}): PictureChoice => ({
  url, tile: null, film: false, bare: false, src: `himind://files/item/1/${url}.webp`, width: 900, height: 600, current: false, ...over,
});
const tile = (n: number) => ({ x: n * 300, y: 0, width: 300, height: 600 });
const medium = (role: PromptMedium['role']): PromptMedium => ({
  role, url: `https://example.com/${role}`, src: 'himind://files/prompt/1/图 1.webp', small: null,
  width: 900, height: 600, seconds: null, frames: [], sheet: false,
});
const named = (kind: Prompt['kind'], ...roles: PromptMedium['role'][]) => swapName({ kind, media: roles.map(medium), segments: [] } as unknown as Prompt);

test('菜单里那一项照墙上露着的叫；空着的是添加，参考图不算（防：没有图的写「更换图片」，点开也不知道换掉的是哪张）', () => {
  expect([named('image', 'image'), named('image', 'cover'), named('image'), named('image', 'reference')]).toEqual(['更换图片', '更换图片', '添加图片', '添加图片']);
  expect([named('video', 'video', 'cover'), named('video', 'cover'), named('video', 'image'), named('video')])
    .toEqual(['更换视频', '更换视频', '更换图片', '添加图片或视频']);
});

test('念的名字照原文数，一格说是哪张图的第几格；角上只写整张、视频', () => {
  const all = [choice('封面'), choice('a', { tile: tile(0) }), choice('a', { tile: tile(1) }), choice('a'), choice('v', { film: true })];
  expect(choiceNames(all)).toEqual(['第 1 张图', '第 2 张图的第 1 格', '第 2 张图的第 2 格', '第 2 张图，整张', '第 1 段视频']);
  expect(all.map((one) => markOf(one, all))).toEqual([null, null, null, '整张', '视频']);
});

test('最底下那一句：没下载的有几张；一张都没有的说清是没下载还是原文里没有；只有一张的也说（防：小面板打开一片空白）', () => {
  const said = (count: number, missing: number, kind: Prompt['kind'] = 'image') =>
    swapNote({ choices: Array.from({ length: count }, (_, n) => choice(`${n}`)), missing }, kind);
  expect([said(3, 0), said(3, 2), said(1, 0), said(1, 2), said(0, 4), said(0, 0)])
    .toEqual([null, '另有 2 张未下载', '原文中只有这一张', '另有 2 张未下载', '原文中的图片未下载', '原文中没有图片']);
  expect([said(3, 2, 'video'), said(1, 0, 'video'), said(0, 1, 'video'), said(0, 0, 'video')])
    .toEqual(['另有 2 个文件未下载', '原文中只有这一个', '原文中的图片和视频未下载', '原文中没有图片和视频']);
});
