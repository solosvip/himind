// 删评论（第 1 段第 11 张工单）：网页读得懂后台照样例回的，网页发的和样例一样（app/Tests/Samples/WindowMessages.json，
// Swift 那边 WindowMessageSamplesTests、CommentRoutesTests 也照它核对）。
import { expect, test } from 'vitest';
import samples from '../../../../app/Tests/Samples/WindowMessages.json';
import { parseDeleted } from './commentProtocol';
import { createShell, type Transport } from './shell';

test('删好了回的：读得懂，写错了算读不懂', () => {
  expect(parseDeleted(samples.deleted)).toEqual(['104', '105']);
  expect(parseDeleted({ deleted: [] })).toEqual([]);
  // 防：后台写错了，提示条写出「已删除 undefined 条」或者把数字当编号
  for (const bad of [{}, { deleted: '104' }, { deleted: [104] }, { deleted: ['104', null] }]) expect(parseDeleted(bad)).toBeNull();
});

test('删几条、仅保留作者本人：网页发的和样例一样（防：字段名、顺序和后台对不上，后台回 400）', () => {
  const sent: unknown[] = [];
  const transport: Transport = { post: (message) => sent.push(message), listen: () => {} };
  const shell = createShell(transport);
  void shell.deleteComments(7, { comments: ['104', '105'] });
  void shell.deleteComments(7, { keep: 'author' });
  const web = samples.webToShell;
  const [, some, keep] = sent as { id: number }[];
  // 编号是这一个外框里第几回问的，样例里按全部样例排的号写
  expect([{ ...some, id: 23 }, { ...keep, id: 24 }]).toEqual([web.deleteComments, web.keepAuthor]);
});
