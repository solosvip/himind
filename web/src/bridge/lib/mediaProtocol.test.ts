// 平台视频（抖音这条线第 02 张：后台第一回真给视频）：列表那一行当视频卡片画、打开时的视频详情，和后台对着同一份样例。
import { expect, test } from 'vitest';
import samples from '../../../../app/Tests/Samples/WindowMessages.json';
import { parseMedia } from './mediaProtocol';
import { parseTranscript } from './transcribeProtocol';
import { parseItems } from './protocol';

test('抖音那一行：写了时长、没写几张图，当视频卡片画，标题是那一行的标题、封面是配图头一样（防：抖音的卡片没封面、没时长）', () => {
  const [item] = parseItems({ items: [samples.douyinItem] }) ?? [];
  const cover = { src: 'himind://files/thumb/15/1.webp?v=3', width: 1618, height: 2160 };
  expect(item?.video).toEqual({ title: '虚构的山里露营', cover, duration: '12:29', file: null });
  expect(item?.note).toBeUndefined();
  const [waiting] = parseItems({ items: [{ ...samples.douyinItem, media: [] }] }) ?? [];
  expect(waiting?.video?.cover).toBeNull();
  // 小红书的视频笔记也写时长，但写了几张图，照旧当图文画
  const [xhs] = parseItems({ items: [samples.xhsVideoItem] }) ?? [];
  expect(xhs?.video).toBeUndefined();
  expect(parseItems({ items: [{ ...samples.douyinItem, duration: 3 }] })).toBeNull();
});

test('本机的视频那一行（拖进来的）：类型、大小照后台写的，放不了的没有时长也照样当视频卡片画（防：列表里写成空的作者名）', () => {
  const [item] = parseItems({ items: [samples.localVideoItem] }) ?? [];
  expect(item?.video).toEqual({ title: '旅行 vlog', cover: null, duration: '0:02', file: { ext: 'MP4', size: '2 KB' } });
  const { duration, ...unplayable } = samples.localVideoItem;
  expect(duration).toBe('0:02');
  expect(parseItems({ items: [unplayable] })?.[0]?.video).toEqual({ title: '旅行 vlog', cover: null, duration: null, file: { ext: 'MP4', size: '2 KB' } });
});

test('本机文件的详情（拖进来的 PDF、MD）：PDF 是原文件的地址和几页，MD 是正文；搜不到字时带着后台写的那一句（防：三边字段对不上，详情打不开；扫描件不提醒）', () => {
  const trouble = '文件中没有可识别的文字（可能是扫描件），其内容无法搜索。';
  expect(parseMedia(samples.localPdfDetail)).toEqual({ kind: 'pdf', id: 42, view: 'himind://files/local/42/original', pages: [], pageCount: 320, trouble });
  expect(parseMedia(samples.localMdDetail)).toEqual({ kind: 'md', id: 43, text: '# 读书笔记\n\n![图](配图/a.png)\n\n关键是复利思维。' });
  // 原件只在备份里的带着那一份（电脑上的文件第 05 张）；读不懂只是没有「从备份恢复」，正文照旧
  const backup = { folder: '收藏/文件/2026-12-22 读书笔记', kinds: ['broken'], images: [], videos: [], places: ['t7'], restoring: false, original: true };
  expect(parseMedia({ ...samples.localMdDetail, backup })).toMatchObject({ backup: { original: true, problem: null } });
  expect(parseMedia({ ...samples.localMdDetail, backup: { ...backup, damaged: true } })).toMatchObject({ backup: { damaged: true } });
  expect(parseMedia({ ...samples.localMdDetail, backup: { ...backup, kinds: ['别的'] } })).not.toHaveProperty('backup');
  expect(parseMedia({ ...samples.localMdDetail, trouble: 3 })).toBeNull();
});

test('抖音的视频详情：简介照原样分行、能放的地址、画面宽高、视频叫什么和下没下、视频文字；没写简介、比例的读成空的（防：字段对不上，详情里放不了）', () => {
  expect(parseMedia(samples.douyinMedia)).toEqual({
    kind: 'video',
    id: 15,
    summary: '第一次带猫去露营，*它* 比我还兴奋。\n第二行 #露营 #带猫出门',
    transcript: parseTranscript(samples.douyinMedia.transcript),
    lines: [],
    play: 'https://www.douyin.com/aweme/v1/play/?video_id=v0200fg10000fake0000000000000001',
    embed: null,
    player: null,
    progress: null,
    page: null,
    parts: [],
    counts: null,
    ratio: { width: 1080, height: 1920 },
    file: { name: '2.mp4', state: 'remote', error: null },
    backup: null,
    uncaptioned: null,
    link: null,
  });
  expect(parseMedia(samples.douyinMedia)).toMatchObject({ transcript: { state: 'done', progress: 1 } });
  const { summary: _, ratio: __, transcript: ___, ...bare } = samples.douyinMedia;
  expect(parseMedia(bare)).toMatchObject({ summary: '', ratio: null, transcript: null });
});

test('哔哩哔哩的视频详情（哔哩哔哩这条线第 06 张）：没下到本机时没有能放的地址，没下成的带着原因（防：详情里只剩一张点不动的封面，不知道为什么）', () => {
  expect(parseMedia(samples.biliMedia)).toMatchObject({ play: null, embed: null, file: { name: '2.mp4', state: 'failed', error: '需要大会员才能观看' } });
  expect(parseMedia({ ...samples.biliMedia, error: 3 }), '防：原因写坏了当没有原因').toBeNull();
});

test('哔哩哔哩没带来字幕的原因、这一集自己的地址（哔哩哔哩这条线第 08 张）：别的来源不写是 null；原因不认识、地址不是网址的整条读不懂（防：原因写错了，详情当没事一样不说）', () => {
  const link = 'https://www.bilibili.com/video/BV1Fake00002?p=2';
  expect(parseMedia(samples.biliMediaUncaptioned)).toMatchObject({ uncaptioned: 'login', link, transcript: null });
  expect(parseMedia(samples.biliMedia)).toMatchObject({ uncaptioned: null, link: null });
  for (const uncaptioned of ['unread', 'unopened']) expect(parseMedia({ ...samples.biliMediaUncaptioned, uncaptioned })).toMatchObject({ uncaptioned });
  expect(parseMedia({ ...samples.biliMediaUncaptioned, uncaptioned: 'none' })).toBeNull();
  expect(parseMedia({ ...samples.biliMediaUncaptioned, link: 'javascript:alert(1)' })).toBeNull();
});

test('多集的哔哩哔哩视频（哔哩哔哩这条线第 07 张）：看的是第几集、每一集下没下和下到几成、点封面马上放的地址、几个数（防：选集出不来，点了没下的一集不知道下到哪了）', () => {
  const media = parseMedia(samples.biliMediaParts);
  expect(media).toMatchObject({
    page: 2, progress: 34, file: { name: '2.mp4', state: 'pending' }, counts: { views: 5000, likes: 300, coins: 100, favorites: 200 },
    player: 'https://player.bilibili.com/player.html?bvid=BV1Fake00002&p=2&autoplay=1&danmaku=0',
  });
  expect(media?.kind === 'video' && media.parts).toEqual([
    { page: 1, title: '认识刨子', file: '1.mp4', seconds: 500, state: 'done', error: null, progress: null },
    { page: 2, title: '磨刨刀', file: '2.mp4', seconds: 750, state: 'pending', error: null, progress: 34 },
    { page: 3, title: '刨第一块板', file: '3.mp4', seconds: null, state: 'failed', error: '无法连接网络', progress: null },
    { page: 4, title: '收尾', file: '4.mp4', seconds: 620, state: 'remote', error: null, progress: null },
  ]);
  expect(parseMedia({ ...samples.biliMediaParts, counts: { views: 5000 } }))
    .toMatchObject({ counts: { views: 5000, likes: null, coins: null, favorites: null } });
});

test('马上放的地址只认哔哩哔哩官方播放器那一页，别的地址、写坏了的一集整条读不懂（防：嵌进窗口的框去了别的网页）', () => {
  for (const player of ['https://player.bilibili.com.example.com/player.html?bvid=x', 'http://player.bilibili.com/player.html?bvid=x', 'javascript:alert(1)']) {
    expect(parseMedia({ ...samples.biliMediaParts, player }), player).toBeNull();
  }
  expect(parseMedia({ ...samples.biliMediaParts, parts: [{ page: 1, title: '认识刨子', state: 'done' }] })).toBeNull();
  expect(parseMedia({ ...samples.biliMediaParts, progress: 101 })).toBeNull();
  expect(parseMedia({ ...samples.biliMediaParts, counts: { views: '5000' } })).toBeNull();
});

test('YouTube 的视频详情（YouTube这条线第 05 张）：放的地址是空字，读成 null；嵌着放的是本机中转页；文件是视频编号；文字稿带是哪种字幕（防：空地址整条读不懂，详情说读不出简介）', () => {
  expect(parseMedia(samples.youtubeMedia)).toMatchObject({
    play: null,
    embed: 'http://127.0.0.1:17861/v1/youtube/play?v=fakeVid0001',
    ratio: { width: 1280, height: 720 },
    file: { name: 'fakeVid0001', state: 'remote' },
    transcript: { state: 'done', models: { transcribed: 'YouTube 人工字幕（en）', tidied: null, translated: null } },
  });
});

test('嵌着放的地址只认本机中转页：别的网址整条读不懂，不写是 null（防：窗口里嵌进随便哪个网页）', () => {
  expect(parseMedia({ ...samples.youtubeMedia, embed: 'https://www.youtube.com/embed/fakeVid0001' })).toBeNull();
  expect(parseMedia({ ...samples.youtubeMedia, embed: 'http://127.0.0.1.example.com/x' })).toBeNull();
  expect(parseMedia({ ...samples.douyinMedia })).toMatchObject({ embed: null });
});

test('视频文字（抖音这条线第 07 张）：没转过不写、读成 null；写了读不懂整条读不懂（防：半截的状态画成没转过、又叫人点「转写」）', () => {
  expect(parseMedia({ ...samples.douyinMedia, transcript: { state: 'queued', progress: 0, segments: [] } })).toMatchObject({ transcript: { state: 'queued' } });
  expect(parseMedia({ ...samples.douyinMedia, transcript: { state: 'done' } })).toBeNull();
  expect(parseMedia({ ...samples.douyinMedia, transcript: [] })).toBeNull();
});

test('视频叫什么、下没下（抖音这条线第 03 张）：都不写是 null（本机的视频文件）；只写一样、下没下写的不认识整条读不懂（防：菜单照半截的写）', () => {
  const { file: _, state: __, ...local } = samples.douyinMedia;
  expect(parseMedia(local)).toMatchObject({ file: null });
  expect(parseMedia({ ...samples.douyinMedia, state: 'done' })).toMatchObject({ file: { name: '2.mp4', state: 'done' } });
  expect(parseMedia({ ...local, file: '2.mp4' })).toBeNull();
  expect(parseMedia({ ...local, state: 'remote' })).toBeNull();
  expect(parseMedia({ ...samples.douyinMedia, state: 'stored' })).toBeNull();
  expect(parseMedia({ ...samples.douyinMedia, file: '' })).toBeNull();
});

test('只在备份里的视频（待定第 163 张）：带着是哪个、哪类、在哪个备份位置，和图文详情同一份；读不懂只是没有，详情照旧（防：只在备份里的抖音视频没处恢复）', () => {
  const backup = { folder: '收藏/抖音/@虚构的博主/2026-12-15 虚构的山里露营', kinds: ['only'], images: [], videos: ['2.mp4'], places: ['t7'], restoring: false };
  expect(parseMedia({ ...samples.douyinMedia, backup })).toMatchObject({ file: { name: '2.mp4' }, backup: { ...backup, problem: null } });
  expect(parseMedia({ ...samples.douyinMedia, backup: { folder: 1 } })).toMatchObject({ file: { name: '2.mp4' }, backup: null });
});
