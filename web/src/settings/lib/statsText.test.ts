// 设置「统计」页上要的几样怎么算（统计页第 01～03 张）。
import { describe, expect, it } from 'vitest';
import type { LibraryStats } from '../../bridge';
import {
  askedNote, barHeights, costText, dayLabels, durationText, indexNote, mediaLines, meterShares, numberText, recentText, sourceLines, transcribeNote, wordsText,
} from './statsText';

const zero = { today: 0, week: 0, month: 0, year: 0, all: 0 };
const stats = (sources: string[]): LibraryStats => ({
  saved: zero,
  days: [],
  sources: sources.map((source) => ({ source, saved: { ...zero, all: 1 } })),
  tidy: { unread: 0, starred: 0, unsorted: 0, trashed: 0, categories: 0, authors: 0 },
  topAuthors: [],
  media: { kinds: [], videosThisMonth: 0 },
  ai: null,
  knowledge: null,
  service: null,
});

describe('统计页', () => {
  it('数字写全、千位加逗号，不写「万」（防：统计页写成 1.2万 看不出准数）', () => {
    expect([0, 999, 1000, 12_345, 1_234_567].map(numberText)).toEqual(['0', '999', '1,000', '12,345', '1,234,567']);
  });

  it('来源照侧栏的顺序，不照后台回的顺序；不认识的来源排最后、照编号写、没有图标（防：表里的顺序和侧栏对不上）', () => {
    const lines = sourceLines(stats(['web', 'zzz', 'x', 'wechat']));
    expect(lines.map((one) => one.name)).toEqual(['X', '公众号', '网页', 'zzz']);
    expect(lines.map((one) => one.icon)).toEqual(['x', 'wechat', 'globe', undefined]);
  });

  it('最后一根是今天，往前一天一根；跨年的写上年份（防：柱子和日子错一天）', () => {
    expect(dayLabels(4, new Date(2026, 0, 2, 9))).toEqual(['2025年12月30日', '2025年12月31日', '1月1日', '今天']);
    expect(dayLabels(3, new Date(2026, 2, 1, 0, 5))).toEqual(['2月27日', '2月28日', '今天']);
  });

  it('柱子和作者的细条照最多的那个顶满；全是 0 时都是 0，不除出 NaN（防：新资料库的统计页画出满格或画不出来）', () => {
    expect(barHeights([0, 5, 10])).toEqual([0, 50, 100]);
    expect(barHeights([0, 0])).toEqual([0, 0]);
    expect(meterShares([200, 50])).toEqual([100, 25]);
    expect(meterShares([])).toEqual([]);
  });

  it('最近 30 天一共几条、日均几条（四舍五入）；一天都没有时不除以 0', () => {
    expect(recentText([1, 2, 2])).toBe('5 条，日均 2 条');
    expect(recentText([1200, 0])).toBe('1,200 条，日均 600 条');
    expect(recentText([])).toBe('0 条，日均 0 条');
  });

  it('收得少的写「日均不到 1 条」（防：新资料库里收了 2 条，写着「日均 0 条」，像没收）', () => {
    const days = (count: number) => [count, ...Array<number>(29).fill(0)];
    expect(recentText(days(2))).toBe('2 条，日均不到 1 条');
    expect(recentText(days(15))).toBe('15 条，日均 1 条');
    expect(recentText(days(0))).toBe('0 条，日均 0 条');
  });

  it('媒体表：图片、动图、视频、头像照顺序；个数照统计、多大照已用空间，哪样没读到那几格是空的（防：没数完写成 0、几种串了行）', () => {
    const kinds = (['image', 'clip', 'video', 'avatar'] as const).map((name, n) => ({ name, stored: n + 1, remote: 10 * n, failed: 100 * n }));
    const sizes = [{ name: 'image' as const, bytes: 5 }, { name: 'avatar' as const, bytes: 0 }];
    expect(mediaLines({ kinds, videosThisMonth: 0 }, sizes)).toEqual([
      { id: 'image', name: '图片', cells: [1, { bytes: 5 }, 0, 0] },
      { id: 'clip', name: '动图', cells: [2, null, 10, 100] },
      { id: 'video', name: '视频', cells: [3, null, 20, 200] },
      { id: 'avatar', name: '头像', cells: [4, { bytes: 0 }, 30, 300] },
    ]);
    expect(mediaLines(null, null).map((one) => one.cells)).toEqual(Array(4).fill([null, null, null, null]));
  });

  it('视频文字合起来多长：照分钟四舍五入，整点不写「0 分钟」，几千小时加逗号（防：写成秒数、写成「1 小时 0 分钟」）', () => {
    expect([0, 29, 30, 59 * 60, 3600, 3600 + 29, 138_000, 3_600_000].map(durationText))
      .toEqual(['不到 1 分钟', '不到 1 分钟', '1 分钟', '59 分钟', '1 小时', '1 小时', '38 小时 20 分钟', '1,000 小时']);
  });

  it('「视频转写」下面的小字：是 0 的那样不写，一样都没有就不出小字（防：写一串「0 个等待转写，0 个转写失败」）', () => {
    const ai = { transcribed: 412, seconds: 138_000, waiting: 3, failed: 6, proofread: 0, translated: 0, semantic: null };
    expect(transcribeNote(ai)).toBe('总时长 38 小时 20 分钟，3 个等待转写，6 个转写失败');
    expect(transcribeNote({ ...ai, waiting: 0, failed: 0 })).toBe('总时长 38 小时 20 分钟');
    expect(transcribeNote({ ...ai, transcribed: 0, seconds: 0, failed: 0 })).toBe('3 个等待转写');
    expect(transcribeNote({ ...ai, transcribed: 0, seconds: 0, waiting: 0, failed: 0 })).toBeNull();
  });

  it('「语义搜索索引」下面的小字：一共是建好的加还差的；都建好了不写「0 条尚未建立索引」', () => {
    expect(indexNote({ indexed: 4102, remaining: 131 })).toBe('共 4,233 条，131 条尚未建立索引');
    expect(indexNote({ indexed: 12, remaining: 0 })).toBe('共 12 条，都已建立索引');
  });

  it('大约多少字：一万以内写到百位，往上写几万，十万以内带一位小数（防：小字里一长串数；9960 写成「10,000 字」和「1 万字」两样）', () => {
    expect([0, 99, 100, 3249, 9949].map(wordsText)).toEqual(['不到 100 字', '不到 100 字', '约 100 字', '约 3,200 字', '约 9,900 字']);
    expect([9950, 12_499, 99_400, 99_600, 1_204_000, 23_456_789].map(wordsText)).toEqual([
      '约 1 万字', '约 1.2 万字', '约 9.9 万字', '约 10 万字', '约 120 万字', '约 2346 万字',
    ]);
  });

  it('「向 AI 提问」下面的小字：最近 30 天几次，一共发送、收到多少字', () => {
    const one = { topics: 0, trunks: 0, entries: 0, items: 0, waiting: 0, asks: 1312, recentAsks: 1056, sent: 1_204_000, got: 183_500, cost: null };
    expect(askedNote(one)).toBe('最近 30 天 1,056 次。共发送约 120 万字，收到约 18 万字');
  });

  it('费用写到美分，千位加逗号；不到一美分的不写成 $0.00（防：花了一点点看着像没花）', () => {
    expect([0, 0.004, 0.01, 1.234, 12_345.6].map(costText)).toEqual(['$0.00', '不到 $0.01', '$0.01', '$1.23', '$12,345.60']);
  });
});
