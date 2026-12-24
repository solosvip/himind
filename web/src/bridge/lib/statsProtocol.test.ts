// 设置「统计」的格式（统计页第 01 张）：后台照样例写的网页读得懂，网页发的和样例一样（app/Tests/Samples/WindowMessages.json，Swift 那边照同一份核对）。
import { describe, expect, test } from 'vitest';
import samples from '../../../../app/Tests/Samples/WindowMessages.json';
import { createShell, type Transport } from './shell';
import { parseLibraryStats, STATS_DAYS } from './statsProtocol';

describe('统计', () => {
  test('样例读得懂：各时间段、各来源、30 天、整理、作者（作者照作者目录的读法，没下好头像的是 null）', () => {
    const stats = parseLibraryStats(samples.stats);
    expect(stats?.saved).toEqual({ today: 12, week: 86, month: 342, year: 2918, all: 4286 });
    expect(stats?.days).toHaveLength(STATS_DAYS);
    expect(stats?.days.at(-1)).toBe(12);
    expect(stats?.sources).toEqual([
      { source: 'x', saved: { today: 9, week: 61, month: 248, year: 2101, all: 3102 } },
      { source: 'wechat', saved: { today: 3, week: 25, month: 94, year: 817, all: 1184 } },
    ]);
    expect(stats?.tidy).toEqual({ unread: 1204, starred: 187, unsorted: 963, trashed: 24, categories: 14, authors: 326 });
    expect(stats?.topAuthors.map((one) => [one.source, one.author.name, one.author.count, one.author.avatar])).toEqual([
      ['x', '工具箱阿木', 214, 'himind://files/avatar/x/123456?v=1731301234'],
      ['wechat', '纸上谈兵', 121, null],
    ]);
    expect(stats?.media).toEqual({
      kinds: [
        { name: 'image', stored: 18240, remote: 312, failed: 46 },
        { name: 'clip', stored: 402, remote: 18, failed: 3 },
        { name: 'video', stored: 1136, remote: 529, failed: 37 },
        { name: 'avatar', stored: 326, remote: 0, failed: 5 },
      ],
      videosThisMonth: 64,
    });
    expect(stats?.ai).toEqual({
      transcribed: 412, seconds: 138000, waiting: 3, failed: 6, proofread: 355, translated: 1284, semantic: { indexed: 4102, remaining: 131 },
    });
    expect(stats?.knowledge).toEqual({
      topics: 57, trunks: 4, entries: 320, items: 86, waiting: 3, asks: 312, recentAsks: 56, sent: 1_204_000, got: 183_500, cost: 1.25,
    });
    expect(stats?.service).toEqual({ startedAt: new Date('2026-11-06T19:30:00Z'), restarts: 1 });
  });

  test('有一处读不懂整个不认（防：页上画出一半对一半错的数）', () => {
    const bad = (change: Record<string, unknown>) => parseLibraryStats({ ...samples.stats, ...change });
    expect(bad({ days: samples.stats.days.slice(1) })).toBeNull();
    expect(bad({ days: [...samples.stats.days.slice(1), -1] })).toBeNull();
    expect(bad({ saved: { ...samples.stats.saved, week: 1.5 } })).toBeNull();
    expect(bad({ sources: [{ source: 'x' }] })).toBeNull();
    expect(bad({ sources: undefined })).toBeNull();
    expect(bad({ tidy: { ...samples.stats.tidy, authors: '326' } })).toBeNull();
    expect(bad({ top_authors: [{ source: 'x', author: { id: 1 } }] })).toBeNull();
    // 媒体：少一种、顺序错、数写坏、没写本月的视频（统计页第 02 张）
    const kinds = samples.stats.media.kinds;
    expect(bad({ media: { ...samples.stats.media, kinds: kinds.slice(1) } })).toBeNull();
    expect(bad({ media: { ...samples.stats.media, kinds: [kinds[1], kinds[0], kinds[2], kinds[3]] } })).toBeNull();
    expect(bad({ media: { ...samples.stats.media, kinds: [{ ...kinds[0], failed: -1 }, ...kinds.slice(1)] } })).toBeNull();
    expect(bad({ media: { kinds } })).toBeNull();
    // 旧后台（第 01 张那一版）不写媒体：别的照读，媒体是 null（防：窗口先换了新的、后台还是旧的那一会儿，整页统计都读不出来）
    expect(bad({ media: undefined })).toMatchObject({ media: null, saved: { all: samples.stats.saved.all } });
    // AI 处理（第 03 张）：语义搜索没开不写 semantic，是 null（页上写「未打开」）；数写坏、semantic 写坏整个不认；旧后台不写别的照读
    const ai = samples.stats.ai;
    expect(bad({ ai: { ...ai, semantic: undefined } })?.ai?.semantic).toBeNull();
    expect(bad({ ai: { ...ai, seconds: 1.5 } })).toBeNull();
    expect(bad({ ai: { ...ai, semantic: { indexed: 1 } } })).toBeNull();
    expect(bad({ ai: undefined })).toMatchObject({ ai: null, saved: { all: samples.stats.saved.all } });
    // 后台开了多久、重启几次（第 05 张）：时间、次数写坏整个不认；旧后台不写别的照读
    const service = samples.stats.service;
    expect(bad({ service: { ...service, started_at: '前天' } })).toBeNull();
    expect(bad({ service: { ...service, restarts: -1 } })).toBeNull();
    expect(bad({ service: undefined })).toMatchObject({ service: null, saved: { all: samples.stats.saved.all } });
    // 知识库（知识库第 08 张）：一次都没拆过不写，别的照读；接口没报过花了多少不写 cost，是 null（页上没有「费用」）；数写坏整个不认
    const knowledge = samples.stats.knowledge;
    expect(bad({ knowledge: undefined })).toMatchObject({ knowledge: null, saved: { all: samples.stats.saved.all } });
    expect(bad({ knowledge: { ...knowledge, cost: undefined } })?.knowledge).toMatchObject({ cost: null, asks: 312 });
    expect(bad({ knowledge: { ...knowledge, recent_asks: undefined } })).toBeNull();
    expect(bad({ knowledge: { ...knowledge, cost: '1.25' } })).toBeNull();
    expect(parseLibraryStats(null)).toBeNull();
  });

  test('要统计发的和样例一样（防：后台读不懂网页发的，统计页一直说没读到）', async () => {
    const sent: { type: string; id: number }[] = [];
    let receive: (raw: unknown) => void = () => {};
    const transport: Transport = { post: (message) => sent.push(message as { type: string; id: number }), listen: (listener) => void (receive = listener) };
    const shell = createShell(transport);
    const reading = shell.stats.read();
    expect({ ...sent[sent.length - 1], id: samples.webToShell.requestStats.id }).toEqual(samples.webToShell.requestStats);
    receive({ type: 'response', id: sent[sent.length - 1]?.id, status: 200, body: samples.stats });
    expect((await reading).ok).toBe(true);
  });
});
