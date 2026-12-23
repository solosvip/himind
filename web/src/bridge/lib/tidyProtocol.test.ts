// 「整理备份」的格式（备份整理第 04 张）：后台照样例写的网页读得懂，网页发的和样例一样（app/Tests/Samples/WindowMessages.json，Swift 那边照同一份核对）。
import { describe, expect, test } from 'vitest';
import samples from '../../../../app/Tests/Samples/WindowMessages.json';
import { parseBackup } from './backupProtocol';
import { createShell, type Transport } from './shell';
import { parseTidyCounts, parseTidyList } from './tidyProtocol';

/** 接一个假的传话，发出去的记下来，回话照 answer 回 */
function wired(answer: (message: { method: string; path: string }) => unknown) {
  const sent: { type: string; id: number; method: string; path: string; body?: string }[] = [];
  let receive: (raw: unknown) => void = () => {};
  const transport: Transport = {
    post: (message) => {
      const one = message as (typeof sent)[number];
      sent.push(one);
      queueMicrotask(() => receive({ type: 'response', id: one.id, status: 200, body: answer(one) }));
    },
    listen: (listener) => void (receive = listener),
  };
  return { shell: createShell(transport), sent };
}

describe('整理备份', () => {
  test('一类读得懂：有编号的、彻底删除的（没有编号）、备份里也没有的（places 是空的），没写的是 null', () => {
    const items = parseTidyList(samples.tidyList);
    expect(items).toHaveLength(3);
    expect(items?.[0]).toEqual({
      kind: 'only', folder: '收藏/X/@tester/2026-11-02 虚构推文', id: 812, source: 'x', title: '虚构推文：用一张白板讲清楚向量搜索', images: 4, videos: 0,
      files: 0, whole: false, bytes: 3_145_728, at: new Date('2026-11-28T09:12:00Z'), lost: false, places: ['a1b2c3d4', 'c9d0e1f2'], choice: 'keep', due: null,
      problem: null,
    });
    expect(items?.[1]).toMatchObject({ id: null, whole: true, lost: true, choice: 'delete', due: new Date('2026-12-08T10:00:00Z') });
    expect(items?.[2]).toMatchObject({ kind: 'broken', bytes: null, places: [], choice: 'restore', problem: '备份中没有此文件，可从原网站重新下载' });
  });

  test('有一处读不懂整个不认（防：列出半截，用户以为就这么多）', () => {
    const one = samples.tidyList.items[0]!;
    const bad = (change: Record<string, unknown>) => parseTidyList({ items: [...samples.tidyList.items, { ...one, ...change }] });
    expect(bad({ kind: 'all' })).toBeNull();
    expect(bad({ choice: 'burn' })).toBeNull();
    expect(bad({ folder: '' })).toBeNull();
    expect(bad({ images: -1 })).toBeNull();
    expect(bad({ files: undefined })).toBeNull();
    expect(bad({ at: '昨天' })).toBeNull();
    expect(bad({ places: [1] })).toBeNull();
    expect(bad({ lost: 'no' })).toBeNull();
    expect(bad({ id: '812' })).toBeNull();
    expect(parseTidyList({})).toBeNull();
  });

  test('各有几条：跟着备份的回话来；旧后台不写、一条都没有时不写是 null，写坏了整个备份读不懂', () => {
    expect(parseTidyCounts(samples.tidyCounts)).toEqual({
      only: 12, broken: 2, kept: 3, restoring: 4, failed: 1, deleting: 1, due: new Date('2026-12-08T10:00:00Z'), message: '「旧硬盘」未连接，连接后接着恢复',
      eraseMessage: '「NAS」：此位置不允许删除文件，可能已开启防删除保护',
    });
    expect(parseBackup({ ...samples.backup, tidy: samples.tidyCounts })?.tidy?.only).toBe(12);
    expect(parseBackup(samples.backup)?.tidy).toBeNull();
    expect(parseBackup({ ...samples.backup, tidy: { ...samples.tidyCounts, only: 1.5 } })).toBeNull();
  });

  test('列一类、记决定、立即删除发的和样例一样（防：后台读不懂网页发的，用户定了却没记下）', async () => {
    const { shell, sent } = wired((one) => (one.path?.startsWith('/v1/backup/tidy?') ? samples.tidyList : { ...samples.backup, tidy: samples.tidyCounts }));
    const same = (name: 'requestTidy' | 'decideTidy' | 'eraseTidy') =>
      expect({ ...sent.at(-1), id: samples.webToShell[name].id }).toEqual(samples.webToShell[name]);
    expect((await shell.backup.tidy.list('only')).ok).toBe(true);
    same('requestTidy');
    const decided = await shell.backup.tidy.decide([
      { kind: 'only', folder: '收藏/X/@tester/2026-11-02 虚构推文', choice: 'restore' },
      { kind: 'broken', folder: '收藏/小红书/虚构作者/2026-11-10 虚构笔记', choice: null },
    ]);
    expect(decided.ok && decided.value.tidy?.restoring).toBe(4);
    same('decideTidy');
    expect((await shell.backup.tidy.erase(['收藏/YouTube/虚构频道/2026-10-15 虚构视频'])).ok).toBe(true);
    same('eraseTidy');
  });
});
