// 设置「统计」的「占用空间」分哪几段（统计页第 04 张）。
import { describe, expect, it } from 'vitest';
import type { Storage } from '../../bridge';
import { sliceSize, spaceSlices } from './spaceSlices';

const GB = 1e9;
const storage: Storage = {
  parts: [
    { name: 'items', bytes: 30 * GB },
    { name: 'database', bytes: 2 * GB },
    { name: 'cache', bytes: 0.5 * GB },
    { name: 'models', bytes: 5 * GB },
    { name: 'runtimes', bytes: 3 * GB },
    { name: 'other', bytes: 0.1 * GB },
  ],
  media: [
    { name: 'image', bytes: 8 * GB },
    { name: 'clip', bytes: 1 * GB },
    { name: 'video', bytes: 19 * GB },
    { name: 'avatar', bytes: 0.2 * GB },
  ],
  semanticIndex: 1.3 * GB,
  free: 400 * GB,
  total: 40.6 * GB,
  measuredAt: new Date('2026-12-05T10:00:00Z'),
  measuring: false,
};

describe('占用空间分哪几段', () => {
  it('六段照小样的顺序；图片含动图和头像，正文是收藏里除了媒体的，数据库和其他扣掉语义索引（防：同一块算两遍、漏一块）', () => {
    const slices = spaceSlices(storage)!;
    expect(slices.map((one) => [one.name, Math.round(one.bytes / 1e6)])).toEqual([
      ['视频', 19_000],
      ['图片', 9_200],
      ['正文', 1_800],
      ['本地模型和运行环境', 8_000],
      ['语义搜索索引', 1_300],
      ['数据库和其他', 1_300],
    ]);
  });

  it('六段加起来就是资料库一共多大，和「资料库」页的已用空间对得上', () => {
    const sum = spaceSlices(storage)!.reduce((total, one) => total + one.bytes, 0);
    expect(Math.round(sum)).toBe(Math.round(storage.total));
  });

  it('一回都没数过、升级前数的（没分开数媒体、没单独数语义索引）：不分段，等数完（防：把没分开的整块画成「正文」）', () => {
    expect(spaceSlices({ ...storage, measuredAt: null })).toBeNull();
    expect(spaceSlices({ ...storage, media: [] })).toBeNull();
    expect(spaceSlices({ ...storage, semanticIndex: null })).toBeNull();
  });

  it('每段写多大：本地模型没下写「未下载」，语义索引没建写「未建立」，别的 0 写「0 KB」', () => {
    expect(sliceSize({ key: 'models', name: '本地模型和运行环境', bytes: 0 })).toBe('未下载');
    expect(sliceSize({ key: 'index', name: '语义搜索索引', bytes: 0 })).toBe('未建立');
    expect(sliceSize({ key: 'video', name: '视频', bytes: 0 })).toBe('0 KB');
    expect(sliceSize({ key: 'index', name: '语义搜索索引', bytes: 1.3 * GB })).toBe('1.3 GB');
  });
});
