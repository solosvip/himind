// 废纸篓和撤销（第 1 段第 15 张工单）：网页读得懂后台照样例回的，网页发的和样例一样（app/Tests/Samples/WindowMessages.json，
// Swift 那边 WindowMessageSamplesTests、TrashRoutesTests 也照它核对）。
import { expect, test } from 'vitest';
import samples from '../../../../app/Tests/Samples/WindowMessages.json';
import { parseTallies } from './markProtocol';
import { binOf, parseItems } from './protocol';
import { createShell, type Transport } from './shell';
import { parsePurged, parseUndone, undoable } from './trashProtocol';

const changed = (body: unknown) => {
  const fields = body as { changed?: unknown };
  return Array.isArray(fields.changed) ? (fields.changed as number[]) : null;
};

test('能撤的操作带撤销编号；什么都没变的没有；编号写错了整个算读不懂', () => {
  expect(undoable(changed)(samples.undoable)).toEqual({ value: [7], undo: 3 });
  expect(undoable(changed)({ changed: [] })).toEqual({ value: [], undo: null });
  // 防：撤销编号读错了，⌘Z 撤到别的一步上
  for (const bad of [0, -1, '3', 1.5]) expect(undoable(changed)({ changed: [7], undo: bad })).toBeNull();
});

test('彻底删掉了哪几条、撤了一步变回去的那几条：读得懂，写错了算读不懂', () => {
  expect(parsePurged(samples.purged)).toEqual([7]);
  expect(parseUndone(samples.undone)).toEqual({ changed: [7, 5], categories: true });
  for (const bad of [{}, { purged: ['7'] }, { purged: 7 }]) expect(parsePurged(bad)).toBeNull();
  for (const bad of [{}, { changed: [7] }, { changed: [7], categories: 'yes' }, { changed: ['7'], categories: false }]) expect(parseUndone(bad)).toBeNull();
});

test('废纸篓里的那一条写着 trashed；各来源废纸篓里几条，旧后台没写算 0，写错了算读不懂', () => {
  expect(parseItems(samples.trashedLookup)?.map((item) => item.trashed)).toEqual([true]);
  expect(parseItems(samples.lookup)?.every((item) => !item.trashed)).toBe(true);
  expect(parseTallies(samples.tallies)?.sources[0]?.trashed).toBe(2);
  const [x] = samples.tallies.sources;
  const { trashed: _, ...old } = x!;
  expect(parseTallies({ sources: [old] })?.sources[0]?.trashed).toBe(0);
  // 防：侧栏废纸篓旁写出「-1」
  expect(parseTallies({ sources: [{ ...old, trashed: -1 }] })).toBeNull();
});

test('归档的：为什么归档读得出来，废纸篓里的没有；归档几个另数；归档、只要归档的，网页发的和样例一样（GitHub这条线第 14 张）', () => {
  const [one] = parseItems(samples.archivedLookup)!;
  expect([one!.trashed, one!.archived, binOf(one!)]).toEqual([true, 'unstarred', 'archived']);
  expect(parseItems(samples.trashedLookup)!.map(binOf)).toEqual([true]);
  expect(parseItems(samples.lookup)!.map(binOf)).toEqual([false, false]);
  expect(parseTallies(samples.tallies)?.sources[0]?.archived).toBe(3);
  const sent: unknown[] = [];
  const shell = createShell({ post: (message) => sent.push(message), listen: () => {} });
  void shell.archive([7]);
  void shell.page({ source: 'github', limit: 3000, trash: 'archived' });
  const asked = (sent as { id: number }[]).slice(-2).map((message, n) => ({ ...message, id: 999 + n }));
  expect(asked).toEqual([samples.webToShell.archiveItems, samples.webToShell.requestArchived]);
});

test('放进废纸篓、彻底删除、清空、撤销、要废纸篓里的一段、自动标读：网页发的和样例一样', () => {
  const sent: unknown[] = [];
  const transport: Transport = { post: (message) => sent.push(message), listen: () => {} };
  const shell = createShell(transport);
  void shell.trash([7], true);
  void shell.purge({ ids: [7] });
  void shell.purge({ source: 'x' });
  void shell.undo(3);
  void shell.page({ source: 'x', limit: 3000, trash: true });
  void shell.mark([7], { read: true }, { quiet: true });
  const web = samples.webToShell;
  // 编号是这一个外框里第几回问的，样例里按全部样例排的号写
  const asked = (sent as { id: number }[]).slice(-6).map((one, n) => ({ ...one, id: 25 + n }));
  expect(asked).toEqual([web.trashItems, web.purgeItems, web.emptyTrash, web.undo, web.requestTrash, web.markQuiet]);
});

test('撤的那一步后台记不住了（410）：是 gone，⌘Z 接着撤更早的；名字被占了（409）是没撤成，说为什么', async () => {
  let receive: (raw: unknown) => void = () => {};
  const answers = [
    { status: 410, body: { error: '这一步已撤销，或已超出可撤销的范围' } },
    { status: 409, body: { error: '已有名为「写作」的分类' } },
  ];
  const transport: Transport = {
    post: (message) => {
      if (message.type !== 'request') return;
      const answer = answers.shift();
      const { id } = message;
      if (answer) setTimeout(() => receive({ type: 'response', id, ...answer }), 0);
    },
    listen: (handler) => {
      receive = handler;
    },
  };
  const shell = createShell(transport);
  expect(await shell.undo(3)).toMatchObject({ ok: false, reason: 'gone' });
  expect(await shell.undo(4)).toMatchObject({ ok: false, reason: 'failed', message: '已有名为「写作」的分类' });
});
