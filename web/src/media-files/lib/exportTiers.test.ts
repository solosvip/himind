// 「导出 ▸ 视频 ▸」下一级列哪几档（YouTube这条线第 10 张）：照列表那一行记的画面宽高算最高几 p，1080p 以上要这台 Mac 能转格式才列。
import { describe, expect, test } from 'vitest';
import type { Item } from '../../bridge';
import { exportTiers, linesOf, tierName } from './exportTiers';

const youtube = (width: number, height: number, id = 7) =>
  ({ id, source: 'youtube', media: [{ kind: 'video', width, height, thumb: null }] }) as unknown as Item;

describe('导出 YouTube 视频挑几 p', () => {
  test('几 p 照短边算，宽银幕照长边折成 16:9（1920×800 也叫 1080p）', () => {
    expect(linesOf(1920, 1080)).toBe(1080);
    expect(linesOf(1080, 1920)).toBe(1080);
    expect(linesOf(1920, 800)).toBe(1080);
    expect(linesOf(3840, 2160)).toBe(2160);
  });

  test('列到这条最高那档为止：只到 720p 的不列 1080p；4K 的能转格式时从 2160p 列起', () => {
    expect(exportTiers([youtube(1280, 720)], true)).toEqual([720, 480, 360]);
    expect(exportTiers([youtube(3840, 2160)], true)).toEqual([2160, 1440, 1080, 720, 480, 360]);
    expect(exportTiers([youtube(1918, 1078)], true)[0], '差一点点的也算那一档').toBe(1080);
  });

  test('这台 Mac 不能转格式：1080p 以上不列（防：点了 4K 下半天才说转不了）', () => {
    expect(exportTiers([youtube(3840, 2160)], false)).toEqual([1080, 720, 480, 360]);
  });

  test('竖着的 Shorts 照宽算（防：1080×1920 算成只剩 720p 以下）', () => {
    expect(exportTiers([youtube(1080, 1920)], false)[0]).toBe(1080);
  });

  test('几条一起照最清楚的那条；没记宽高的照 1080p；夹着别的来源、只剩一档的不分档', () => {
    expect(exportTiers([youtube(640, 360, 1), youtube(1280, 720, 2)], true)[0]).toBe(720);
    expect(exportTiers([youtube(0, 0)], true)[0]).toBe(1080);
    const tweet = { id: 3, source: 'x', media: [{ kind: 'video', width: 1280, height: 720, thumb: null }] } as unknown as Item;
    expect(exportTiers([youtube(1280, 720), tweet], true)).toEqual([]);
    expect(exportTiers([youtube(640, 360)], true)).toEqual([]);
    expect(exportTiers([], true)).toEqual([]);
  });

  test('菜单里写法：2K、4K 带上熟悉的叫法', () => {
    expect([2160, 1440, 1080].map(tierName)).toEqual(['2160p（4K）', '1440p（2K）', '1080p']);
  });
});
