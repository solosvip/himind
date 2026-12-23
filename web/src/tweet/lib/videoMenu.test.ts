import { describe, expect, it, vi } from 'vitest';
import type { DetailVideo } from '../../bridge';
import type { MenuEntry } from '../../parts';
import { currentLines, qualityEntries, qualityName, qualitySize, qualitySrc, videoEntries, videoNote } from './videoMenu';

const video = (over: Partial<DetailVideo> = {}): DetailVideo => ({
  file: '2.mp4',
  src: 'himind://files/item/7/2.mp4?v=1',
  state: 'done',
  error: null,
  lines: 720,
  transcript: null,
  number: null,
  qualities: [
    { lines: 360, width: 640, height: 360, bytes: 1_040_000, src: null },
    { lines: 720, width: 1280, height: 720, bytes: 17_000_000, src: null },
    { lines: 1080, width: 1920, height: 1080, bytes: null, src: null },
  ],
  ...over,
});
const items = (entries: ReturnType<typeof videoEntries>) => entries.flatMap((one) => (one.kind === undefined || one.kind === 'item' ? [one] : []));

describe('视频的下载菜单', () => {
  it('右键的「下载视频 ▸」下一级：和播放器「⋯」里的各档一样；挑存好的那档不再下（待定第 48 张）', () => {
    const download = vi.fn();
    const entries = qualityEntries(video(), download);
    expect(entries.map((one) => ('label' in one ? one.label : one.kind))).toEqual(['360p', '720p', '1080p']);
    const [low, stored] = items(entries);
    stored!.onSelect!();
    low!.onSelect!();
    expect(download.mock.calls).toEqual([[360]]);
  });

  it('每档写几 p 和约多大；存好的那档打勾；估不出大小的写明（防：写成「约 NaN MB」）', () => {
    const entries = items(qualityEntries(video(), () => {}));
    expect(entries.map((one) => [one.label, one.value, one.checked])).toEqual([
      ['360p', '约 1 MB', false],
      ['720p', '约 17 MB', true],
      ['1080p', '大小未知', false],
    ]);
    expect(qualitySize({ lines: 720, width: 1, height: 1, bytes: 2_720_000, src: null })).toBe('约 2.7 MB');
  });

  it('几 p 写成常见的几档（待定第 23 张）：X 给的 480×270、640×360、1080×606 写 270p、360p、720p，不写「606p」；下的照真的几 p', () => {
    const download = vi.fn();
    const odd = video({
      state: 'remote',
      lines: 606,
      qualities: [
        { lines: 270, width: 480, height: 270, bytes: 500_000, src: null },
        { lines: 360, width: 640, height: 360, bytes: 1_040_000, src: null },
        { lines: 606, width: 1080, height: 606, bytes: 9_000_000, src: null },
      ],
    });
    const entries = items(qualityEntries(odd, download));
    expect(entries.map((one) => one.label)).toEqual(['270p', '360p', '720p']);
    entries[2]!.onSelect!();
    expect(download.mock.calls).toEqual([[606]]);
    expect(videoNote({ ...odd, state: 'pending' })).toBe('正在下载 720p');
    // 竖着拍的按短边：1080×1920 是 1080p；离两档一样近（600 在 480 和 720 正中间）归大的那档
    expect(qualityName({ lines: 1080 })).toBe('1080p');
    expect(qualityName({ lines: 600 })).toBe('720p');
    expect(qualityName({ lines: 3000 })).toBe('2160p');
  });

  it('两档写出来一样（352、360 都是 360p）只列一档：留大的；存好的是小的那档时留它，打勾对得上', () => {
    const twin = (over: Partial<DetailVideo>) =>
      video({ qualities: [{ lines: 352, width: 626, height: 352, bytes: 900_000, src: null }, { lines: 360, width: 640, height: 360, bytes: 1_040_000, src: null }, { lines: 720, width: 1280, height: 720, bytes: 17_000_000, src: null }], ...over });
    const download = vi.fn();
    const remote = items(qualityEntries(twin({ state: 'remote' }), download));
    expect(remote.map((one) => one.label)).toEqual(['360p', '720p']);
    remote[0]!.onSelect!();
    expect(download.mock.calls).toEqual([[360]]);
    const stored = items(qualityEntries(twin({ state: 'done', lines: 352 }), download));
    expect(stored.map((one) => [one.label, one.checked])).toEqual([['360p', true], ['720p', false]]);
  });

  it('挑别的一档叫后台下；挑已经存好的那档不再下（防：点了白白重下一遍）', () => {
    const download = vi.fn();
    const entries = items(qualityEntries(video(), download));
    entries[2]!.onSelect!();
    entries[1]!.onSelect!();
    expect(download.mock.calls).toEqual([[1080]]);
  });

  it('没下的（从原网站看）哪档都不打勾，挑哪档都下，720p 也下（防：没下的以为已经存好了）', () => {
    const download = vi.fn();
    const entries = items(qualityEntries(video({ state: 'remote', src: 'https://video.twimg.com/a.mp4' }), download));
    expect(entries.every((one) => !one.checked)).toBe(true);
    entries[1]!.onSelect!();
    expect(download.mock.calls).toEqual([[720]]);
  });

  it('正在下的那档写「正在下载」', () => {
    expect(items(qualityEntries(video({ state: 'pending', lines: 1080 }), () => {}))[2]!.value).toBe('正在下载 · 大小未知');
  });

  it('左上角那一句：在下、没下成写原因；存好了、只从原网站看的不写', () => {
    expect(videoNote(video({ state: 'pending', lines: 1080 }))).toBe('正在下载 1080p');
    expect(videoNote(video({ state: 'failed', error: '无法连接网络' }))).toBe('720p 下载失败：无法连接网络');
    expect(videoNote(video())).toBeNull();
    expect(videoNote(video({ state: 'remote' }))).toBeNull();
    // 读不出画面大小的（几 p 是 0）：不写「0p」
    expect(videoNote(video({ state: 'pending', lines: 0 }))).toBe('正在下载');
    expect(videoNote(video({ state: 'failed', lines: 0, error: '无法连接网络' }))).toBe('下载失败：无法连接网络');
  });
});

describe('播放器「⋯」的菜单（待定第 26 张）', () => {
  const online = (over: Partial<DetailVideo> = {}) =>
    video({ qualities: video().qualities.map((one) => ({ ...one, src: `https://video.twimg.com/${one.lines}.mp4` })), ...over });
  const menu = (one: DetailVideo, over: Partial<Parameters<typeof videoEntries>[1]> = {}) =>
    videoEntries(one, { playing: { lines: currentLines(one), pick: () => {} }, download: () => {}, link: 'https://x.com/a/status/1/video/1', openLink: () => {}, ...over });
  const labels = (entries: readonly MenuEntry[]) => entries.map((one) => (one.kind === 'separator' ? '' : one.label));
  const choices = (entries: readonly MenuEntry[]) => entries.flatMap((one) => (one.kind === 'choices' ? [...one.options] : []));

  it('清晰度、下载视频、在 X 上查看', () => {
    expect(labels(menu(online()))).toEqual(['清晰度', '下载视频', '在 X 上查看']);
  });

  it('清晰度在一行里直接挑：各档，正在放的那档选着；挑哪档就换哪档（防：不知道现在看的是哪档）', () => {
    const pick = vi.fn();
    const all = choices(menu(online(), { playing: { lines: 1080, pick } }));
    expect(all.map((one) => [one.label, one.checked])).toEqual([['360p', false], ['720p', false], ['1080p', true]]);
    all[0]!.onSelect();
    expect(pick.mock.calls).toEqual([[360]]);
  });

  it('五档以上一行放不下：改成下一级，这一行右边写现在放的是几 p（防：挤成一团）', () => {
    const many = (count: number) => [270, 360, 480, 720, 1080].slice(0, count).map((lines) => ({ lines, width: lines * 2, height: lines, bytes: null, src: `https://video.twimg.com/${lines}.mp4` }));
    expect(choices(menu(online({ qualities: many(4) }))).length).toBe(4);
    const [first] = items(menu(online({ qualities: many(5) })));
    expect([first!.label, first!.value, items([...first!.submenu!]).length]).toEqual(['清晰度', '720p', 5]);
  });

  it('存好了的给了删除（下载与导出第 03 张）：「下载视频」下面是「删除已下载的视频」，没图标；没下好的、没给删除的没有这一项', () => {
    const remove = vi.fn();
    const entries = menu(online(), { remove });
    expect(labels(entries)).toEqual(['清晰度', '下载视频', '删除已下载的视频', '在 X 上查看']);
    const last = items(entries).find((one) => one.label === '删除已下载的视频');
    expect(last?.icon).toBeUndefined();
    last?.onSelect?.();
    expect(remove).toHaveBeenCalledOnce();
    // 防：还没下进资料库的也让删，点了说「没有已下载的视频」
    expect(labels(menu(online({ state: 'remote' }), { remove }))).not.toContain('删除已下载的视频');
    expect(labels(menu(online()))).not.toContain('删除已下载的视频');
  });

  it('给了导出（下载与导出第 04 张）：「下载视频」下面是「导出视频 ▸」，各档写多大、不打勾，存好的那档也能导（防：存好的那档点了没反应）', () => {
    const exportTo = vi.fn();
    const entries = menu(online(), { exportTo, remove: () => {} });
    expect(labels(entries)).toEqual(['清晰度', '下载视频', '导出视频', '删除已下载的视频', '在 X 上查看']);
    const sub = items([...items(entries).find((one) => one.label === '导出视频')!.submenu!]);
    expect(sub.map((one) => [one.label, one.value, one.checked, one.radio])).toEqual([
      ['360p', '约 1 MB', undefined, undefined],
      ['720p', '约 17 MB', undefined, undefined],
      ['1080p', '大小未知', undefined, undefined],
    ]);
    sub[1]!.onSelect!();
    sub[2]!.onSelect!();
    expect(exportTo.mock.calls).toEqual([[720], [1080]]);
    // 列表里放的、X 没给各档的：没有这一项
    expect(labels(menu(online(), { download: undefined, link: null }))).not.toContain('导出视频');
    expect(labels(menu(online({ qualities: [] }), { exportTo }))).not.toContain('导出视频');
  });

  it('别的档没有在线地址（以前后台给的）、只有一档：没有「清晰度」这一项（防：点了放不出来）', () => {
    expect(labels(menu(video()))).toEqual(['下载视频', '在 X 上查看']);
  });

  it('列表里放的：没有「下载视频」，没有「在 X 上查看」', () => {
    expect(labels(menu(online(), { download: undefined, link: null }))).toEqual(['清晰度']);
  });

  it('正在另下一档、没下成：哪档都不选着，放的照旧是原来那份；挑一档就在线放（防：还在放 720p，写成 1080p）', () => {
    for (const state of ['pending', 'failed'] as const) {
      const one = online({ state, lines: 1080 });
      expect(choices(menu(one)).some((level) => level.checked)).toBe(false);
      expect(qualitySrc(one, currentLines(one))).toBe('himind://files/item/7/2.mp4?v=1');
      expect(qualitySrc(one, 1080)).toBe('https://video.twimg.com/1080.mp4');
    }
  });

  it('放哪个地址：现在这份放 src（存好的是本机的），别的在线放；那一档没有地址退回现在这份', () => {
    expect(qualitySrc(online(), 720)).toBe('himind://files/item/7/2.mp4?v=1');
    expect(qualitySrc(online(), 1080)).toBe('https://video.twimg.com/1080.mp4');
    expect(qualitySrc(video(), 1080)).toBe('himind://files/item/7/2.mp4?v=1');
  });
});
