// 补下载那几条的格式（媒体下载第 02 张）：后台照样例写的网页读得懂，网页发的和样例一样（app/Tests/Samples/WindowMessages.json，Swift 那边照同一份核对）。
import { describe, expect, test } from 'vitest';
import samples from '../../../../app/Tests/Samples/WindowMessages.json';
import { BACKFILL_PATHS, parseBackfill, parseBackfillPlan, parseLocalMedia } from './backfillProtocol';
import { createShell, type Transport } from './shell';

describe('补下载', () => {
  test('后台回的补到哪了、要补多少、已下载的内容占多少读得懂；哪一步不认识、数不对就整个不认', () => {
    const none = { images: 0, videos: 0, bytes: 0, seconds: 0 };
    expect(parseBackfill(samples.backfill)).toEqual({
      phase: 'resting', done: 1000, total: 4230, seconds: 9800, restUntil: new Date('2026-11-21T08:30:00Z'), missing: none,
    });
    expect(parseBackfill({ ...samples.backfill, rest_until: undefined, phase: 'idle' })).toMatchObject({ phase: 'idle', restUntil: null });
    expect(parseBackfill({ ...samples.backfill, phase: 'sleeping' })).toBeNull();
    expect(parseBackfill({ ...samples.backfill, done: -1 })).toBeNull();
    expect(parseBackfill({ ...samples.backfill, missing: { images: 1 } })).toBeNull();
    expect(parseBackfill({ ...samples.backfill, rest_until: '下午' })).toBeNull();
    expect(parseBackfillPlan(samples.backfillPlan)).toEqual({ images: 3230, videos: 0, bytes: 969_000_000, seconds: 11690 });
    expect(parseBackfillPlan({ ...samples.backfillPlan, videos: 1.5 })).toBeNull();
    expect(parseLocalMedia(samples.localMedia)).toEqual({ bytes: 1_739_000_000, files: 5120, singles: null });
    expect(parseLocalMedia({ bytes: 1 })).toBeNull();
    // 单独下载的另算（下载与导出第 05 张）：几个、多大；写坏了整个不认
    expect(parseLocalMedia(samples.localMediaWithSingles)).toEqual({ bytes: 1_739_000_000, files: 5120, singles: { bytes: 48_000_000, files: 6 } });
    expect(parseLocalMedia({ ...samples.localMediaWithSingles, singles: { files: 6 } })).toBeNull();
  });

  test('网页发的和样例一样：要补到哪了、要补多少、开始、暂停、量已下载的内容、删掉、连单独下载的一起删（编号是发的第几条，不比）', () => {
    const sent: object[] = [];
    const transport: Transport = { post: (message) => sent.push(message), listen: () => {} };
    const shell = createShell(transport);
    void shell.backfill.state();
    void shell.backfill.plan({ images: ['x'], videos: ['x'] });
    void shell.backfill.start({ images: ['x'], videos: ['x'] });
    void shell.backfill.pause(true);
    void shell.backfill.local({ images: ['x'], videos: ['x'] });
    void shell.backfill.remove({ images: ['x'], videos: ['x'] });
    void shell.backfill.remove({ images: ['x'], videos: ['x'] }, true);
    const web = samples.webToShell;
    const mine = sent.slice(-7);
    const names = [
      'requestBackfill', 'planBackfill', 'startBackfill', 'pauseBackfill', 'measureLocalMedia', 'removeLocalMedia', 'removeLocalMediaWithSingles',
    ] as const;
    names.forEach((name, index) =>
      expect({ ...mine[index], id: web[name].id }).toEqual(web[name]),
    );
    void shell.backfill.start({ images: [], videos: ['bili'] }, true);
    expect({ ...sent.at(-1), id: web.startBackfillTools.id }).toEqual(web.startBackfillTools);
    for (const name of ['planBackfill', 'removeLocalMedia'] as const) expect(BACKFILL_PATHS).toContain(web[name].path);
  });
});
