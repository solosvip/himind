// 按意思搜（搜索第 05 张）：网页发的请求和样例一样，后台回的排好的一串、「正在准备」读得懂
// （app/Tests/Samples/WindowMessages.json，Swift 那边 SemanticSearchTests 也照它核对）。搜图片、视频（第 07 张）：命中的那张、能搜的数、请求。
import { expect, test } from 'vitest';
import samples from '../../../../app/Tests/Samples/WindowMessages.json';
import { parseMediaCounts, parseSemantic } from './semanticProtocol';
import { createShell, type Transport } from './shell';

test('排好的一串读得懂：照后台的顺序，命中的是正文还是评论里的哪一段、关键词搜不搜得到', () => {
  const results = parseSemantic(samples.semanticResults);
  expect(results?.preparing).toBe(false);
  expect(results?.items.map((one) => one.id)).toEqual([9, 7]);
  expect(results?.hits).toEqual([
    { id: 9, part: 'body', text: '讲大模型怎么记住很久以前的对话：把旧的对话压成几句摘要，要用时再找回来', exact: false, media: null },
    { id: 7, part: 'comment', text: '这个长记忆的思路和我们组用的一样\n摘要放在最前面', exact: true, media: null },
  ]);
  // 只是一字不差搜到的：没有那一段
  expect(parseSemantic(samples.semanticExactOnly)?.hits).toEqual([{ id: 7, part: null, text: null, exact: true, media: null }]);
  expect(parseSemantic(samples.semanticPreparing)).toEqual({ preparing: true, items: [], hits: [] });
  // 本地模型统一管理第 02 张：在准备是因为先补装库；写的不是 true 整个读不懂
  expect(parseSemantic(samples.semanticUpdating)).toEqual({ preparing: true, updating: true, items: [], hits: [] });
  expect(parseSemantic({ ...samples.semanticUpdating, updating: 1 })).toBeNull();
  // 第 04 张：转文字为这一回搜索让了路；写的不是字整个读不懂
  expect(parseSemantic(samples.semanticPaused)).toEqual({ preparing: true, paused: '转写', items: [], hits: [] });
  expect(parseSemantic({ ...samples.semanticPaused, paused: 1 })).toBeNull();
  expect(parseSemantic({ ...samples.semanticPaused, paused: null })).toEqual({ preparing: true, items: [], hits: [] });
});

test('够不够像（待定第 260 张）：比较接近的带 near；一条都没有的带着查过几条、几条没字；没写的不多出来，写错了整个读不懂', () => {
  expect(parseSemantic(samples.semanticNear)).toMatchObject({ near: true, items: [{ id: 7 }], hits: [{ part: 'body', exact: false }] });
  expect(parseSemantic(samples.semanticNothing)).toEqual({ preparing: false, looked: { items: 640, left: 46 }, items: [], hits: [] });
  const plain = parseSemantic(samples.semanticResults)!;
  expect('near' in plain || 'looked' in plain).toBe(false);
  expect(parseSemantic({ ...samples.semanticNear, near: 'yes' })).toBeNull();
  expect(parseSemantic({ ...samples.semanticNothing, looked: { items: 640 } })).toBeNull();
  expect(parseSemantic({ ...samples.semanticNothing, looked: { items: -1, left: 0 } })).toBeNull();
});

test('防：hits 和 items 对不上（少一条、顺序换了、part 写了 text 没写）时悄悄错位——整个算读不懂', () => {
  const good = samples.semanticResults;
  expect(parseSemantic({ ...good, hits: good.hits.slice(1) })).toBeNull();
  expect(parseSemantic({ ...good, hits: [...good.hits].reverse() })).toBeNull();
  expect(parseSemantic({ ...good, hits: [{ ...good.hits[0], text: undefined }, good.hits[1]] })).toBeNull();
  expect(parseSemantic({ ...good, hits: [{ ...good.hits[0], part: 'title' }, good.hits[1]] })).toBeNull();
  expect(parseSemantic({ ...good, preparing: 'no' })).toBeNull();
});

test('命中画面的读得懂：哪个文件、第几秒、行里第几张、小图；能搜的数带着还没算完的', () => {
  expect(parseSemantic(samples.semanticPictures)?.hits[0]?.media).toEqual({
    kind: 'video',
    name: '6.mp4',
    second: 64,
    comment: false,
    tile: 4,
    thumb: 'himind://files/thumb/7/5.webp?v=1731301234',
  });
  expect(parseMediaCounts(samples.semanticMediaCounts)).toEqual({ images: 120, videos: 0, waitingImages: 3, waitingVideos: 0 });
  // 防：数读错了（负数、少写了还没算完的）面板照着说「没下载」
  expect(parseMediaCounts({ ...samples.semanticMediaCounts, waiting_videos: undefined })).toBeNull();
  expect(parseMediaCounts({ ...samples.semanticMediaCounts, images: -1 })).toBeNull();
  const good = samples.semanticPictures;
  const broken = (media: Record<string, unknown>) => ({ ...good, hits: [{ ...good.hits[0], media: { ...good.hits[0]!.media, ...media } }] });
  expect(parseSemantic(broken({ kind: 'gif' }))).toBeNull();
  expect(parseSemantic(broken({ tile: 'first' }))).toBeNull();
  // 没写的几样（图片没有秒数、行里没有它、没有小图）是 null
  expect(parseSemantic(broken({ kind: 'image', second: undefined, tile: undefined, thumb: undefined }))?.hits[0]?.media).toMatchObject({ second: null, tile: null, thumb: null });
});

test('搜图片的请求、要能搜的数的请求和样例一样：搜字不写 what；要数的不带 q', () => {
  const sent: unknown[] = [];
  const transport: Transport = { post: (message) => sent.push(message), listen: () => {} };
  const shell = createShell(transport);
  void shell.semantic({ source: 'x', search: { q: '海边的日落' }, comments: true, what: 'image' });
  const day = { from: new Date(1_794_240_000_000), to: new Date(1_794_326_400_000) };
  void shell.semanticMedia({ source: 'x', search: { q: '不该带上', ...day }, comments: true });
  void shell.semantic({ source: 'x', search: { q: '字' }, what: 'text' });
  const [, pictures, counts, text] = sent as { id: number; path: string }[];
  expect({ ...pictures, id: 122 }).toEqual(samples.webToShell.requestSemanticPictures);
  expect({ ...counts, id: 123 }).toEqual(samples.webToShell.requestSemanticMedia);
  expect(text?.path).not.toContain('what=');
});

test('请求和样例一样：字去掉两头的空格，含评论、收藏时间照写；等向量服务起来的带 wait', () => {
  const sent: unknown[] = [];
  const transport: Transport = { post: (message) => sent.push(message), listen: () => {} };
  const shell = createShell(transport);
  void shell.semantic({ source: 'x', search: { q: '  讲长记忆 的那篇 ', from: new Date(1_794_240_000_000), to: new Date(1_794_326_400_000) }, comments: true });
  void shell.semantic({ source: 'x', search: { q: '讲长记忆' }, wait: true });
  const [, first, second] = sent as { id: number; path: string }[];
  expect({ ...first, id: 120 }).toEqual(samples.webToShell.requestSemantic);
  expect({ ...second, id: 121 }).toEqual(samples.webToShell.requestSemanticWait);
});
