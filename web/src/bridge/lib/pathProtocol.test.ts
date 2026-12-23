// 复制路径给 AI（第 1 段第 17 张工单）：网页读得懂后台照样例回的，网页发的和样例一样（app/Tests/Samples/WindowMessages.json，
// Swift 那边 WindowMessageSamplesTests、ContentPathsTests、BridgeTests 也照它核对）。
import { expect, test } from 'vitest';
import samples from '../../../../app/Tests/Samples/WindowMessages.json';
import { parsePaths } from './pathProtocol';
import { MAX_COPY } from './protocol';
import { createShell, type Transport } from './shell';

test('后台回的路径：读得懂，写错了算读不懂', () => {
  expect(parsePaths(samples.paths)).toEqual([
    { id: 7, path: '/Users/me/himind资料库/收藏/X/@amu_tools/2026-10-22 一个好用的小工具/内容.md' },
    { id: 9, path: '/Users/me/himind资料库/收藏/X/@quiet/2026-10-20 另一条/内容.md' },
  ]);
  expect(parsePaths({ paths: [] })).toEqual([]);
  // 防：后台写错了，交给 AI 一个 undefined、相对路径，或者对不上是哪一条
  for (const bad of [{}, { paths: '/a' }, { paths: [{ id: 7 }] }, { paths: [{ id: '7', path: '/a' }] }, { paths: [{ id: 7, path: '收藏/内容.md' }] }]) {
    expect(parsePaths(bad)).toBeNull();
  }
});

test('要路径、放进剪贴板：网页发的和样例一样；空的、太长的不发（防：字段名和外框对不上，外框不理，按了没反应）', () => {
  const sent: unknown[] = [];
  const transport: Transport = { post: (message) => sent.push(message), listen: () => {} };
  const shell = createShell(transport);
  void shell.contentPaths([7, 9]);
  shell.copyText(samples.webToShell.copy.text);
  shell.copyText('');
  shell.copyText('字'.repeat(MAX_COPY + 1));
  // 第一条是外框一接上就说的 ready
  const [, asked, copied, ...rest] = sent as { id?: number }[];
  // 编号是这一个外框里第几回问的，样例里按全部样例排的号写
  expect([{ ...asked, id: 31 }, copied]).toEqual([samples.webToShell.requestPaths, samples.webToShell.copy]);
  expect(rest).toEqual([]);
});
