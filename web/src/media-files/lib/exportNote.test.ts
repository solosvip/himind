// 导完、取消了那句怎么说（媒体下载第 04 张）：拿不到的、没导成的都说；「打开文件夹」一条开那一条的，几条开选的文件夹。
// 导一个视频的（下载与导出第 04 张）照导出一张图说：导到哪个文件夹、导成什么名字，「在访达中显示」选中它。
import { expect, test } from 'vitest';
import type { ExportState } from '../../bridge';
import { exportNote } from './exportNote';

const state = (over: Partial<ExportState>): ExportState => ({
  phase: 'done', format: 'markdown', folder: '/导出', total: 1, done: 1, missing: 0, saved: ['/导出/一条'], failures: [], step: null, ...over,
});

test('导完了：说导到哪了（一条写那一条的文件夹，几条写几条），都拿到了打勾；有拿不到的说几个；一条开那一条的文件夹，几条开选的那个', () => {
  const where = { name: '下载', fellBack: null };
  const one = { saved: ['/Users/me/Downloads/2026-12-15 一条'], folder: '/Users/me/Downloads' };
  expect(exportNote(state(one), where))
    .toEqual({ message: '已导出到「下载」：2026-12-15 一条', icon: 'check', open: '/Users/me/Downloads/2026-12-15 一条', action: '打开文件夹' });
  expect(exportNote(state({ ...one, missing: 2 }), where).message).toBe('已导出到「下载」：2026-12-15 一条，2 个文件无法获取');
  expect(exportNote(state({ total: 3, done: 3, saved: ['/导出/a', '/导出/b'], failures: ['第 9 条收藏不存在'], missing: 1 })))
    .toEqual({ message: '已导出 2 条到「导出」，1 个文件无法获取，1 条导出失败', icon: 'info', open: '/导出', action: '打开文件夹' });
  // 退回「下载」的：开始导时另说过找不到哪个，导完只说导进了「下载」
  expect(exportNote(state({ total: 2, done: 2, saved: ['/d/a', '/d/b'], folder: '/d' }), { name: '下载', fellBack: '找不到「T7」文件夹，已改为导出到「下载」' }).message)
    .toBe('已导出 2 条到「下载」');
});

test('一条都没导成：说原因，没有「打开文件夹」', () => {
  expect(exportNote(state({ saved: [], failures: ['第 9 条仅保存了链接，尚未获取内容'] }))).toEqual({
    message: '导出失败：第 9 条仅保存了链接，尚未获取内容',
    icon: 'alert',
    open: null,
    action: '打开文件夹',
  });
  expect(exportNote(state({ total: 2, done: 2, saved: [], failures: ['a', 'b'] }))).toMatchObject({ message: '2 条均导出失败', open: null });
});

test('取消了：导好的几条留着，能打开选的文件夹', () => {
  expect(exportNote(state({ phase: 'cancelled', total: 5, done: 2, saved: ['/导出/a', '/导出/b'] }))).toEqual({
    message: '已取消导出，已导出的 2 条保留',
    icon: 'info',
    open: '/导出',
    action: '打开文件夹',
  });
  expect(exportNote(state({ phase: 'cancelled', total: 5, done: 0, saved: [] }))).toEqual({ message: '已取消导出', icon: 'info', open: null, action: '打开文件夹' });
});

test('导一个视频：说导到哪个文件夹、导成什么名字，按钮在访达里选中它；退回「下载」的先说找不到哪个；没导成说原因', () => {
  const saved = ['/Users/me/Downloads/@amu 2026-10-22.mp4'];
  const video = (over: Partial<ExportState>) => state({ format: 'video', folder: '/Users/me/Downloads', saved, ...over });
  expect(exportNote(video({}), { name: '下载', fellBack: null })).toEqual({
    message: '已导出到「下载」：@amu 2026-10-22.mp4', icon: 'export', open: '/Users/me/Downloads/@amu 2026-10-22.mp4', action: '在访达中显示',
  });
  expect(exportNote(video({}), { name: '下载', fellBack: '找不到「T7」文件夹，已改为导出到「下载」' }).message)
    .toBe('找不到「T7」文件夹，已改为导出到「下载」：@amu 2026-10-22.mp4');
  // 窗口重开过、不知道这批是从哪问来的：照后台说的文件夹写名字
  expect(exportNote(video({ folder: '/Volumes/T7/视频', saved: ['/Volumes/T7/视频/a.mp4'] })).message).toBe('已导出到「视频」：a.mp4');
  expect(exportNote(video({ saved: [], failures: ['原视频已不可访问'] }))).toMatchObject({ message: '导出失败：原视频已不可访问', open: null });
  expect(exportNote(video({ phase: 'cancelled', saved: [] }))).toMatchObject({ message: '已取消导出', open: null });
});
