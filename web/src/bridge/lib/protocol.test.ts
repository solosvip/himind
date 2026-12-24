// 消息格式（第 1 段第 05 张工单）：网页读得懂外框、后台照样例写出来的，网页发的和样例一样。
// 样例和 Swift 那边的检查（app/Tests/ShellTests/WindowMessageSamplesTests.swift）共用一份，谁改了格式两边一起变红。
import { describe, expect, test } from 'vitest';
import samples from '../../../../app/Tests/Samples/WindowMessages.json';
import { parseCounts, parseIncoming, parseItems, parsePage } from './protocol';
import { createShell, type Transport } from './shell';

const toWeb = samples.shellToWeb;

describe('外框发来的样例网页都读得懂', () => {
  const item = {
    id: 7,
    source: 'x',
    sourceId: '1',
    url: 'https://x.com/amu_tools/status/1',
    authorId: '123456',
    authorHandle: 'amu_tools',
    authorName: '工具箱阿木',
    avatar: 'himind://files/avatar/x/123456?v=1731301234',
    lead: '第一行\n第二行',
    media: [
      { kind: 'image', width: 1200, height: 800, thumb: 'himind://files/thumb/7/1.webp?v=1731301234' },
      { kind: 'clip', width: 720, height: 720, thumb: null },
      // 媒体下载第 01 张：不下载的是原网站的地址；原网站拿不到的多一个 gone
      { kind: 'image', width: 1600, height: 900, thumb: 'https://pbs.twimg.com/media/fake-2.jpg?name=small' },
      { kind: 'image', width: 640, height: 480, thumb: null, gone: true },
      // 媒体下载第 03 张：视频的封面（防：列表里有一个视频，整页读不懂）
      { kind: 'video', width: 1280, height: 720, thumb: 'himind://files/thumb/7/5.webp?v=1731301234' },
    ],
    stats: { replies: 128, reposts: 860, likes: 5400, views: 410000 },
    needsCompletion: false,
    read: true,
    starred: true,
    trashed: false,
    // 在编号 2 的分类里（第 13 张）
    categories: [2],
    savedAt: new Date('2026-11-10T01:00:00Z'),
    publishedAt: new Date('2026-10-22T08:00:00Z'),
  };
  // 第二条：旧收藏，没有头像、配图、互动数
  const quiet = {
    id: 9,
    source: 'x',
    sourceId: '2',
    url: 'https://x.com/quiet/status/2',
    authorId: 'u-quiet',
    authorHandle: 'quiet',
    authorName: 'quiet',
    avatar: null,
    lead: '没有配图的旧收藏',
    media: [],
    stats: null,
    needsCompletion: false,
    read: false,
    starred: false,
    trashed: false,
    categories: [],
    savedAt: new Date('2026-11-09T01:00:00Z'),
    publishedAt: new Date('2026-10-22T08:00:00Z'),
  };

  test('列表的一段：字段名换成网页的写法，时间读成日期，带着排第几、一共几条', () => {
    const response = parseIncoming(toWeb.response);
    expect(response).toMatchObject({ type: 'response', id: 1, status: 200 });
    expect(parsePage(response?.type === 'response' ? response.body : null)).toEqual({ items: [item, quiet], start: 3, total: 9 });
    expect(parsePage(samples.page)).toEqual({ items: [item, quiet], start: 3, total: 9 });
  });

  test('文章那一行（公众号这条线第 02 张）：后台写摘要，标题是正文那一行、封面在配图里，读成文章行要的样子', () => {
    const page = parsePage(samples.articlePage);
    expect(page?.items[0]?.article).toEqual({ title: '虚构的公众号文章', summary: '一句话摘要', where: null, generating: false });
    expect(page?.items[0]?.media.map((one) => one.thumb)).toEqual(['https://mmbiz.qpic.cn/fake/cover.jpg']);
    // 推文没有摘要，不算文章
    expect(parsePage(samples.page)?.items.every((one) => one.article === undefined)).toBe(true);
    // 摘要不是字，整条算读不懂
    expect(parseItems({ items: [{ ...samples.articlePage.items[0]!, summary: 3 }] })).toBeNull();
  });

  test('Reddit 的帖子（Reddit这条线第 02 张）：后台多写版块 place，读成文章行的 where；版块不是字整条算读不懂', () => {
    const reddit = { ...samples.articlePage.items[0]!, source: 'reddit', place: 'r/MadeUpModels' };
    expect(parseItems({ items: [reddit] })?.[0]?.article?.where).toBe('r/MadeUpModels');
    expect(parseItems({ items: [{ ...reddit, place: 3 }] })).toBeNull();
  });

  test('平台编号带得进来（知识库认收藏用「来源/编号」）；不是字整条算读不懂', () => {
    const known = { ...samples.articlePage.items[0]!, source_id: '2247480001_1' };
    expect(parseItems({ items: [known] })?.[0]?.sourceId).toBe('2247480001_1');
    expect(parseItems({ items: [{ ...known, source_id: 7 }] })).toBeNull();
  });

  test('按编号再要的几条、时间轴的条数', () => {
    expect(parseItems(samples.lookup)).toEqual([item, quiet]);
    expect(parseCounts(samples.counts)).toEqual({ total: 9, newest: new Date('2026-11-10T01:00:00Z'), oldest: new Date('2026-10-22T08:00:00Z'), counts: [0, 1] });
    // 一条都没有：两个时间都不写
    expect(parseCounts({ total: 0, counts: [] })).toEqual({ total: 0, newest: null, oldest: null, counts: [] });
    // 防：有收藏却没写时间（或读不懂），时间轴从 1970 年画起
    expect(parseCounts({ total: 3, counts: [] })).toBeNull();
    expect(parseCounts({ ...samples.counts, newest: '昨天' })).toBeNull();
    expect(parseCounts({ ...samples.counts, counts: [1, -1] })).toBeNull();
  });

  test('后台在不在、有新东西、窗口在不在前台', () => {
    expect(parseIncoming(toWeb.agentOffline)).toEqual({ type: 'agent', online: false });
    // 待定 07：后台要用户在系统设置里允许——读得出来，网页才说得出去哪里点
    expect(parseIncoming(toWeb.agentApproval)).toEqual({ type: 'agent', online: false, approval: true });
    expect(parseIncoming(toWeb.changed)).toEqual({ type: 'changed', ids: [7, 9] });
    // 防：「全部重取」的 null 被当成读不懂丢掉，列表就一直停在旧的
    expect(parseIncoming(toWeb.changedAll)).toEqual({ type: 'changed', ids: null });
    expect(parseIncoming(toWeb.categories)).toEqual({ type: 'categories' });
    // 知识库动了哪几页的号带进来；不是一串字的当没带，不当读不懂丢掉
    expect(parseIncoming(toWeb.kb)).toEqual({ type: 'kb', ids: ['n0000000301', 'e0000000002'] });
    expect(parseIncoming({ type: 'kb', ids: [7] })).toEqual({ type: 'kb' });
    expect(parseIncoming(toWeb.active)).toEqual({ type: 'active', active: true });
    expect(parseIncoming(toWeb.offline)).toMatchObject({ type: 'response', id: 2, status: 0 });
  });

  test('菜单栏里点了哪一项', () => {
    expect(parseIncoming(toWeb.command)).toEqual({ type: 'command', name: 'back' });
    expect(parseIncoming(toWeb.commandSelectAll)).toEqual({ type: 'command', name: 'selectAll' });
    // 防：外框那边写错名字，网页照着去做一件说不清的事
    expect(parseIncoming({ type: 'command', name: 'reload' })).toBeNull();
    expect(parseIncoming({ type: 'command' })).toBeNull();
  });

  test('外框叫网页打开哪一条（插件的「在 himind 里看」）', () => {
    expect(parseIncoming(toWeb.show)).toEqual({ type: 'show', source: 'wechat', item: 42 });
    // 防：链接是外面来的，编号写成字、写成 0、少了来源，网页照着去一个说不清的地方
    for (const bad of [{ ...toWeb.show, item: '42' }, { ...toWeb.show, item: 0 }, { ...toWeb.show, item: 1.5 }, { type: 'show', item: 42 }]) {
      expect(parseIncoming(bad)).toBeNull();
    }
  });

  test('作者名、头像、图、互动数（第 09 张第三段）：读成网页的写法；给了却读不懂，整条算读不懂', () => {
    const wire = samples.page.items[0]!;
    const full = {
      ...wire,
      author_name: '工具箱阿木',
      avatar: 'himind://files/avatar/x/42?v=1',
      media: [
        { kind: 'image', width: 1200, height: 800, thumb: 'himind://files/thumb/7/1.webp?v=1' },
        { kind: 'clip', width: 720, height: 720, thumb: null },
      ],
      stats: { replies: 128, reposts: 860, likes: 5400, views: null },
    };
    expect(parseItems({ items: [full] })).toEqual([
      {
        ...item,
        authorName: '工具箱阿木',
        avatar: 'himind://files/avatar/x/42?v=1',
        media: [
          { kind: 'image', width: 1200, height: 800, thumb: 'himind://files/thumb/7/1.webp?v=1' },
          { kind: 'clip', width: 720, height: 720, thumb: null },
        ],
        stats: { replies: 128, reposts: 860, likes: 5400, views: null },
      },
    ]);
    // 旧后台没给这几样：按没有读，名字写 @ 后面那个；没说读没读过、标没标星的算没读、没标星（第 12 张），没说在哪些分类里的算哪个都不在（第 13 张）
    const { author_name: _n, avatar: _a, media: _m, stats: _s, needs_completion: _c, read: _r, starred: _t, categories: _k, ...old } = wire;
    expect(parseItems({ items: [old] })).toEqual([{ ...item, authorName: 'amu_tools', avatar: null, media: [], stats: null, read: false, starred: false, trashed: false, categories: [] }]);
    // 显示名字是空的：写 @ 后面那个，不空出一块
    expect(parseItems({ items: [{ ...full, author_name: '' }] })?.[0]?.authorName).toBe('amu_tools');
    // 防：后台写错了格式（尺寸不是非负整数、不认识的种类、互动数是负的、头像不是字符串）却被当成正常数据
    for (const bad of [
      { media: [{ kind: 'image', width: -1, height: 800, thumb: null }] },
      { media: [{ kind: 'image', width: 1200, height: -1, thumb: null }] },
      { media: [{ kind: 'image', width: 1.5, height: 800, thumb: null }] },
      { media: [{ kind: 'image', width: 1200, height: 1.5, thumb: null }] },
      { media: [{ kind: 'image', width: '1200', height: 800, thumb: null }] },
      { media: [{ kind: 'image', width: 1200, height: null, thumb: null }] },
      { media: [{ kind: 'movie', width: 1, height: 1, thumb: null }] },
      { media: [{ kind: 'image', width: 1, height: 1, thumb: null, gone: 'yes' }] },
      { media: {} },
      { stats: { replies: -1, reposts: 0, likes: 0, views: 0 } },
      { avatar: 7 },
      { author_name: null },
      { needs_completion: 'yes' },
      { read: 'yes' },
      { starred: 1 },
      { categories: ['2'] },
      { categories: [0] },
      { categories: 2 },
    ]) {
      expect(parseItems({ items: [{ ...full, ...bad }] })).toBeNull();
    }
  });

  test.each([[0, 800], [1200, 0], [0, 0]])('配图尺寸 %i×%i 是未知：列表不整段失败，按编号再要也原样保留 0', (width, height) => {
    const media = [{ kind: 'image', width, height, thumb: null }];
    const unknown = { ...samples.page.items[0]!, media };
    const page = { ...samples.page, items: [samples.page.items[1]!, unknown] };
    expect(parsePage(page)?.items).toEqual([{ ...quiet }, { ...item, media }]);
    expect(parseItems({ items: [unknown] })).toEqual([{ ...item, media }]);
  });

  test('只存了链接、内容待补全的一条（第 24 张）：读成 needsCompletion，别的照常', () => {
    const page = parsePage(samples.pendingPage);
    expect(page?.items).toHaveLength(1);
    expect(page?.items[0]).toMatchObject({ id: 8, authorHandle: '', authorName: '', needsCompletion: true, media: [], stats: null });
  });

  test('关键词搜索的结果里搜到的那句（待定第 44 张）：有就读成 snippet，没有不写；给了却不是字，整条算读不懂', () => {
    const wire = samples.page.items[0]!;
    expect(parseItems({ items: [{ ...wire, snippet: '…正文里说 Claude code 很好用' }] })?.[0]?.snippet).toBe('…正文里说 Claude code 很好用');
    expect(parseItems({ items: [wire] })?.[0]).not.toHaveProperty('snippet');
    expect(parseItems({ items: [{ ...wire, snippet: 3 }] })).toBeNull();
  });

  test('读不懂的不理，不报错', () => {
    for (const bad of [null, 'agent', { type: 'agent' }, { type: 'changed', ids: ['7'] }, { type: 'response', id: '1', status: 200 }, { type: 'nope' }]) {
      expect(parseIncoming(bad)).toBeNull();
    }
  });

  test('列表里有一条读不懂，整个算读不懂（不悄悄少几条）', () => {
    const [good] = toWeb.response.body.items;
    expect(parseItems({ items: [good, { ...good, saved_at: '昨天' }] })).toBeNull();
    expect(parseItems({ items: [good, { ...good, author_handle: undefined }] })).toBeNull();
    expect(parseItems({})).toBeNull();
  });
});

test('网页发给外框的和样例一样', () => {
  const sent: unknown[] = [];
  const transport: Transport = { post: (message) => sent.push(message), listen: () => {} };
  const shell = createShell(transport);
  void shell.page({ source: 'x', limit: 3, at: { before: 7 } });
  void shell.lookup([7, 9]);
  void shell.counts({ source: 'x', edges: [new Date(1_794_240_000_000), new Date(1_794_326_400_000)] });
  shell.reportControls([{ x: 12, y: 8, w: 38, h: 38 }]);
  shell.placeTraffic(26, 27);
  shell.reportMenu({ sidebar: true, full: false, canFull: true, back: true, forward: false, keys: samples.webToShell.menu.keys });
  const web = samples.webToShell;
  expect(sent).toEqual([web.ready, web.request, web.requestLookup, web.requestCounts, web.controls, web.traffic, web.menu]);
});

test('问一个 GitHub 项目相近的几个（GitHub这条线第 10 张）：和样例一样', () => {
  const sent: { path?: string }[] = [];
  void createShell({ post: (message) => sent.push(message as { path?: string }), listen: () => {} }).related(7);
  expect(sent.at(-1)).toEqual({ ...samples.webToShell.requestRelated, id: 1 });
});

test('打开系统设置的「登录项」：和样例一样（外框一字不差才认，待定 07）', () => {
  const sent: unknown[] = [];
  const shell = createShell({ post: (message) => sent.push(message), listen: () => {} });
  shell.openLoginItems();
  expect(sent.at(-1)).toEqual(samples.webToShell.openLoginItems);
});
