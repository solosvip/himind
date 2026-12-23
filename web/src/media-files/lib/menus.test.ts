// 整条、几条的「下载」「删除已下载的」「导出 ▸」，一张图、一个视频的「下载图片」「删除已下载的…」照现在的样子写（下载与导出第 03 张，规格「菜单写法」）。
import { describe, expect, test, vi } from 'vitest';
import type { FileCounts, MediaFiles } from '../../bridge';
import type { MenuEntry } from '../../parts';
import { imageFileEntries, itemFileEntries, videoFileEntries, videoRemoveEntries } from './menus';
import { fileState } from './oneFile';

const counts = (over: Partial<FileCounts> = {}): FileCounts => ({ done: 0, waiting: 0, failed: 0, remote: 0, gone: 0, exportOnly: 0, ...over });
const files = (images: Partial<FileCounts>, videos: Partial<FileCounts> = {}): MediaFiles => ({ images: counts(images), videos: counts(videos) });
const run = () => ({ download: vi.fn(), remove: vi.fn(), export: vi.fn() });
const labels = (entries: readonly MenuEntry[]) => entries.map((one) => ('label' in one ? one.label : '—'));
const exportsOf = (entries: readonly MenuEntry[]) => {
  const last = entries.at(-1);
  return labels(last && 'submenu' in last ? (last.submenu ?? []) : []);
};

describe('整条、几条的下载和导出', () => {
  test('一条都没下：「下载全部…」写有哪几样（防：只有图片的写成「图片和视频」）', () => {
    expect(labels(itemFileEntries(files({ remote: 3 }), 1, run()))).toEqual(['下载全部图片', '导出']);
    expect(labels(itemFileEntries(files({}, { remote: 1 }), 1, run()))).toEqual(['下载全部视频', '导出']);
    expect(labels(itemFileEntries(files({ remote: 3 }, { failed: 1 }), 1, run()))).toEqual(['下载全部图片和视频', '导出']);
  });

  test('都下好了：只有「删除全部已下载的…」；几条写「删除 N 条已下载的…」', () => {
    expect(labels(itemFileEntries(files({ done: 2 }), 1, run()))).toEqual(['删除全部已下载的图片', '导出']);
    expect(labels(itemFileEntries(files({ done: 2 }, { done: 1 }), 3, run()))).toEqual(['删除 3 条已下载的图片和视频', '导出 3 条']);
  });

  test('一部分下了：两项都有，各写各的那几样（防：下好的是视频、菜单却说删图片）', () => {
    expect(labels(itemFileEntries(files({ remote: 2 }, { done: 1 }), 2, run()))).toEqual(['下载 2 条的图片', '删除 2 条已下载的视频', '导出 2 条']);
  });

  test('没下成的算没下（点了再试）；都在排着时写「正在下载」点不了（防：点一下又排一遍）', () => {
    expect(labels(itemFileEntries(files({ failed: 1 }), 1, run()))).toEqual(['下载全部图片', '导出']);
    const waiting = itemFileEntries(files({ waiting: 2 }), 1, run());
    expect(labels(waiting)).toEqual(['正在下载', '导出']);
    expect(waiting[0]).toMatchObject({ disabled: true });
  });

  test('电脑上拖进来的没有下载记录：导出里照样有原件那一项（防：只给 MD、网页，原件导不出来）', () => {
    const exported: string[] = [];
    const entries = itemFileEntries(files({}), 1, { ...run(), export: (format) => exported.push(format) }, true, [], { label: '文件', icon: 'doc' });
    expect(exportsOf(entries)).toEqual(['文件', 'MD 文档', 'HTML 网页']);
    const [exporting] = entries;
    const first = exporting && 'submenu' in exporting ? exporting.submenu![0] : undefined;
    if (first && 'onSelect' in first) first.onSelect!();
    expect(exported).toEqual(['media']);
  });

  test('原网站已经没有了的不算：只剩拿不到的时没有下载、删除，导出也不给「图片和视频」', () => {
    const gone = itemFileEntries(files({ gone: 2 }), 1, run());
    expect(labels(gone)).toEqual(['导出']);
    expect(exportsOf(gone)).toEqual(['MD 文档', 'HTML 网页']);
  });

  test('导出 ▸ 第一项照有哪几样写，点了导这几样；没有图片视频的只有 MD 文档、HTML 网页', () => {
    const actions = run();
    const entries = itemFileEntries(files({ done: 1 }, { remote: 1 }), 1, actions);
    expect(exportsOf(entries)).toEqual(['图片和视频', 'MD 文档', 'HTML 网页']);
    const last = entries.at(-1);
    const media = last && 'submenu' in last ? last.submenu?.[0] : undefined;
    if (media && 'onSelect' in media) media.onSelect?.();
    expect(actions.export).toHaveBeenCalledWith('media');
    expect(exportsOf(itemFileEntries(files({}), 1, run()))).toEqual(['MD 文档', 'HTML 网页']);
  });

  test('YouTube 的视频导出时才现下（YouTube这条线第 09 张）：导出 ▸ 第一项写「视频」，不出「下载」「删除已下载的」；和推文一起选时照两样写', () => {
    const youtube = itemFileEntries(files({}, { exportOnly: 1 }), 1, run());
    expect(labels(youtube)).toEqual(['导出']);
    expect(exportsOf(youtube)).toEqual(['视频', 'MD 文档', 'HTML 网页']);
    const mixed = itemFileEntries(files({ remote: 2 }, { exportOnly: 1 }), 2, run());
    expect(labels(mixed)).toEqual(['下载 2 条的图片', '导出 2 条']);
    expect(exportsOf(mixed)).toEqual(['图片和视频', 'MD 文档', 'HTML 网页']);
  });

  test('YouTube 视频挑几 p（YouTube这条线第 10 张）：「视频」有下一级列几档，1080p 以上右边写「要转格式」，挑哪档导哪档；没给几档照旧一项', () => {
    const actions = run();
    const entries = itemFileEntries(files({}, { exportOnly: 1 }), 1, actions, true, [2160, 1080, 720]);
    const last = entries.at(-1)!;
    const video = 'submenu' in last ? last.submenu?.[0] : undefined;
    const tiers = video && 'submenu' in video ? (video.submenu ?? []) : [];
    expect(video && 'label' in video ? video.label : null).toBe('视频');
    expect(tiers.map((one) => ('label' in one ? [one.label, 'value' in one ? (one.value ?? '') : ''] : []))).toEqual([
      ['2160p（4K）', '要转格式'],
      ['1080p', ''],
      ['720p', ''],
    ]);
    const pick = tiers[2];
    if (pick && 'onSelect' in pick) pick.onSelect?.();
    expect(actions.export).toHaveBeenCalledWith('media', 720);
    const plain = itemFileEntries(files({}, { exportOnly: 1 }), 1, run());
    const first = (plain.at(-1) as { submenu?: MenuEntry[] }).submenu?.[0];
    expect(first && 'submenu' in first ? first.submenu : undefined, '没给几档：「视频」是一项，不是下一级').toBeUndefined();
  });

  test('废纸篓里的（change 是 false）只有导出', () => {
    expect(labels(itemFileEntries(files({ remote: 1, done: 1 }), 1, run(), false))).toEqual(['导出']);
  });
});

describe('一张图、一个视频的下载和删除', () => {
  const one = () => ({ download: vi.fn(), remove: vi.fn() });
  const exporting: MenuEntry = { label: '导出图片', icon: 'export', submenu: [] };

  test('没下的：下载图片、导出；下好的：导出、删除已下载的图片（删除在最后，免得顺手点到）', () => {
    expect(labels(imageFileEntries('image', 'remote', one(), exporting))).toEqual(['下载图片', '导出图片']);
    expect(labels(imageFileEntries('image', 'failed', one(), exporting))).toEqual(['下载图片', '导出图片']);
    expect(labels(imageFileEntries('image', 'done', one(), exporting))).toEqual(['导出图片', '删除已下载的图片']);
    expect(labels(imageFileEntries('clip', 'done', one(), exporting))).toEqual(['导出图片', '删除已下载的动图']);
  });

  test('正在下的：「正在下载」点不了；原网站没有了的什么都没有；认不出是哪个文件的只有导出', () => {
    const pending = imageFileEntries('image', 'pending', one(), exporting);
    expect(labels(pending)).toEqual(['正在下载', '导出图片']);
    expect(pending[0]).toMatchObject({ disabled: true });
    expect(imageFileEntries('image', 'gone', one(), exporting)).toEqual([]);
    expect(labels(imageFileEntries('image', null, one(), exporting))).toEqual(['导出图片']);
  });

  test('点了叫对的那一样', () => {
    const run = one();
    const [download] = imageFileEntries('image', 'remote', run, exporting);
    if (download && 'onSelect' in download) download.onSelect?.();
    const [, remove] = imageFileEntries('image', 'done', run, exporting);
    if (remove && 'onSelect' in remove) remove.onSelect?.();
    expect([run.download.mock.calls.length, run.remove.mock.calls.length]).toEqual([1, 1]);
  });

  test('只有一档的视频（公众号原版里的）：和图片排法一样，下载、导出、删除已下载的；在下的「正在下载」点不了，原网站没有了的什么都没有', () => {
    const run = { ...one(), exportTo: vi.fn() };
    expect(labels(videoFileEntries('remote', run, false))).toEqual(['下载视频', '导出视频']);
    expect(labels(videoFileEntries('failed', run, false))).toEqual(['下载视频', '导出视频']);
    expect(videoFileEntries('pending', run, false)[0]).toEqual({ label: '正在下载', disabled: true });
    expect(labels(videoFileEntries('done', run, false))).toEqual(['导出视频', '删除已下载的视频']);
    expect(videoFileEntries('gone', run, false)).toEqual([]);
    const [download, exporting] = videoFileEntries('remote', run, true);
    expect([download, exporting]).toMatchObject([{ icon: 'download' }, { icon: 'export' }]);
    for (const entry of [download, exporting]) if (entry && 'onSelect' in entry) entry.onSelect?.();
    const [, remove] = videoFileEntries('done', run, true);
    expect(remove).toMatchObject({ icon: 'trash' });
    if (remove && 'onSelect' in remove) remove.onSelect?.();
    expect([run.download.mock.calls.length, run.exportTo.mock.calls.length, run.remove.mock.calls.length]).toEqual([1, 1, 1]);
  });

  test('视频存好了才有「删除已下载的视频」；右键菜单里带图标，播放器「⋯」里不带', () => {
    expect(videoRemoveEntries('remote', vi.fn(), true)).toEqual([]);
    expect(videoRemoveEntries('done', vi.fn(), true)[0]).toMatchObject({ label: '删除已下载的视频', icon: 'trash' });
    expect(videoRemoveEntries('done', vi.fn(), false)[0]).not.toHaveProperty('icon');
  });

  test('后台回的个数换成一个文件的样子：存好的优先，其次排着的、没下成的、没下的、没有了的', () => {
    const at = (images: Partial<FileCounts>) => fileState(files(images));
    expect([at({ done: 1 }), at({ waiting: 1 }), at({ failed: 1 }), at({ remote: 1 }), at({ gone: 1 }), at({})]).toEqual([
      'done', 'pending', 'failed', 'remote', 'gone', null,
    ]);
  });
});
