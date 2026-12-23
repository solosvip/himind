// 关键词搜索（第 1 段第 18 张工单）：网页发的搜索请求和样例一样，读得懂不写一共几条的一段、菜单栏的「在此页中搜索」「搜索全部内容」
// （app/Tests/Samples/WindowMessages.json，Swift 那边 WindowMessageSamplesTests、SearchRoutesTests 也照它核对）。
import { expect, test } from 'vitest';
import samples from '../../../../app/Tests/Samples/WindowMessages.json';
import { parseIncoming, parsePage } from './protocol';
import { createShell, type Transport } from './shell';

test('搜索的一段不写一共几条：读成 null，不当成 0（防：工具栏写「0 条」、列表以为后面没有了）', () => {
  const page = parsePage(samples.searchPage);
  expect(page?.total).toBeNull();
  expect(page?.items.map((one) => one.id)).toEqual([7]);
  expect(parsePage({ ...samples.searchPage, total: null })?.total).toBeNull();
  expect(parsePage({ ...samples.searchPage, total: '9' })).toBeNull();
  expect(parsePage({ ...samples.searchPage, total: -1 })).toBeNull();
});

test('菜单栏的「在此页中搜索」「搜索全部内容」读得懂', () => {
  expect(parseIncoming(samples.shellToWeb.commandFind)).toEqual({ type: 'command', name: 'find' });
  expect(parseIncoming(samples.shellToWeb.commandFindAll)).toEqual({ type: 'command', name: 'findAll' });
});

test('搜索请求和样例一样：词去掉两头的空格、照网址的写法转好，收藏时间写成毫秒；只有空格的词不写', () => {
  const sent: unknown[] = [];
  const transport: Transport = { post: (message) => sent.push(message), listen: () => {} };
  const shell = createShell(transport);
  void shell.page({ source: 'x', limit: 50, search: { q: '  提示词 Prompt ', from: new Date(1_794_240_000_000), to: new Date(1_794_326_400_000) } });
  void shell.counts({ source: 'x', search: { q: '   ' }, edges: [] });
  const [, page, counts] = sent as { id: number; path: string }[];
  expect({ ...page, id: 34 }).toEqual(samples.webToShell.requestSearch);
  expect(counts?.path).toBe('/v1/items/counts?source=x');
});
