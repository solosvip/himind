// 阅读状态和标星（第 1 段第 12 张工单）：网页读得懂后台照样例回的，网页发的和样例一样（app/Tests/Samples/WindowMessages.json，
// Swift 那边 WindowMessageSamplesTests、MarkRoutesTests 也照它核对）。
import { expect, test } from 'vitest';
import samples from '../../../../app/Tests/Samples/WindowMessages.json';
import { parseMarked, parseTallies } from './markProtocol';
import { createShell, type Transport } from './shell';

test('标过回的、各来源各几条：读得懂，写错了算读不懂', () => {
  expect(parseMarked(samples.marked)).toEqual([7]);
  expect(parseMarked({ changed: [] })).toEqual([]);
  expect(parseTallies(samples.tallies)).toEqual({
    sources: [{ source: 'x', total: 9, unread: 3, starred: 1, trashed: 2, unsorted: 5, archived: 3 }],
    categories: [{ category: 2, source: 'x', count: 4 }],
  });
  // 旧后台没给各分类几条：算一个都没有（第 13 张）
  expect(parseTallies({ sources: samples.tallies.sources })?.categories).toEqual([]);
  // 防：后台写错了，侧栏写出「-1 条未读」或悄悄少一个来源
  for (const bad of [{}, { changed: ['7'] }, { changed: 7 }]) expect(parseMarked(bad)).toBeNull();
  const ok = samples.tallies.sources;
  for (const bad of [
    {},
    { sources: [{ source: 'x', total: 9, unread: -1, starred: 0 }] },
    { sources: [{ source: 'x', total: 9, unread: 3 }] },
    { sources: [{ ...ok[0], archived: -1 }] },
    // 防：侧栏分类旁写出「-1」，或数字安到别的分类上
    { sources: ok, categories: [{ category: 2, source: 'x', count: -1 }] },
    { sources: ok, categories: [{ category: '2', source: 'x', count: 4 }] },
    { sources: ok, categories: {} },
  ]) {
    expect(parseTallies(bad)).toBeNull();
  }
});

test('只要未读的一段、标星、数条数：网页发的和样例一样', () => {
  const sent: unknown[] = [];
  const transport: Transport = { post: (message) => sent.push(message), listen: () => {} };
  const shell = createShell(transport);
  void shell.page({ source: 'x', limit: 3000, filter: 'unread' });
  void shell.mark([7], { starred: true });
  void shell.tallies();
  const web = samples.webToShell;
  const [, unread, mark, tallies] = sent as { id: number }[];
  // 编号是这一个外框里第几回问的，样例里按全部样例排的号写
  expect([{ ...unread, id: 9 }, { ...mark, id: 10 }, { ...tallies, id: 11 }]).toEqual([web.requestUnread, web.requestMark, web.requestTallies]);
});
