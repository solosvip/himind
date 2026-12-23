// 作者（第 1 段第 14 张工单）：网页读得懂后台照样例回的，网页发的和样例一样（app/Tests/Samples/WindowMessages.json，
// Swift 那边 WindowMessageSamplesTests、AuthorRoutesTests 也照它核对）。
import { expect, test } from 'vitest';
import samples from '../../../../app/Tests/Samples/WindowMessages.json';
import { parseAuthor, parseAuthors, parseProfile } from './authorProtocol';
import { parseItems } from './protocol';
import { createShell, type Transport } from './shell';

const amu = {
  id: '123456',
  name: '工具箱阿木',
  handle: 'amu_tools',
  avatar: 'himind://files/avatar/x/123456?v=1731301234',
  initials: 'gjxam',
  letter: 'G',
  count: 2,
  lastSaved: new Date('2026-11-10T01:00:00Z'),
  pinned: true,
};

test('全部作者、资料卡、置顶回的那一个：读得懂；没头像的不写这一项也读得懂', () => {
  const all = parseAuthors(samples.authors);
  expect(all?.[0]).toEqual(amu);
  expect(all?.[1]).toMatchObject({ id: 'u-quiet', avatar: null, letter: 'Q', pinned: false });
  expect(parseProfile(samples.profile)).toEqual({ author: amu, bio: '每天分享一个能直接用的免费工具', url: 'https://x.com/amu_tools' });
  expect(parseProfile({ author: samples.author, url: 'https://x.com/amu_tools' })?.bio).toBeNull();
  expect(parseAuthor(samples.author)).toEqual(amu);
  // 列表里每条带着作者编号；只存了链接的是空的
  expect(parseItems(samples.lookup)?.map((item) => item.authorId)).toEqual(['123456', 'u-quiet']);
  expect(parseItems(samples.pendingPage)?.[0]?.authorId).toBe('');
});

test('写错了算读不懂（防：作者目录里分到不存在的字母下、条数是负的、点进去的作者编号是空的）', () => {
  for (const bad of [
    { ...samples.author, id: '' },
    { ...samples.author, letter: 'g' },
    { ...samples.author, letter: 'AB' },
    { ...samples.author, count: -1 },
    { ...samples.author, pinned: 'yes' },
    { ...samples.author, last_saved: 'yesterday' },
    { ...samples.author, avatar: 7 },
  ]) {
    expect(parseAuthor(bad)).toBeNull();
  }
  expect(parseAuthors({ authors: [samples.author, {}] })).toBeNull();
  expect(parseProfile({ author: samples.author })).toBeNull();
  expect(parseItems({ items: [{ ...samples.lookup.items[0], author_id: 7 }] })).toBeNull();
});

test('要全部作者、资料卡、置顶、作者页：网页发的和样例一样', () => {
  const sent: unknown[] = [];
  const transport: Transport = { post: (message) => sent.push(message), listen: () => {} };
  const shell = createShell(transport);
  void shell.authors.list('x');
  void shell.authors.profile('x', '123456');
  void shell.authors.pin('x', '123456', true);
  void shell.page({ source: 'x', limit: 3000, author: '123456' });
  const web = samples.webToShell;
  const [, list, profile, pin, page] = sent as { id: number }[];
  // 编号是这一个外框里第几回问的，样例里按全部样例排的号写
  expect([{ ...list, id: 19 }, { ...profile, id: 20 }, { ...pin, id: 21 }, { ...page, id: 22 }]).toEqual([
    web.requestAuthors,
    web.requestProfile,
    web.pinAuthor,
    web.requestAuthor,
  ]);
});
