// 图文的详情和列表那一行的卡片数据（公众号这条线第 08 张：后台第一回真给，公众号的小绿书）：和后台对着同一份样例。
import { expect, test } from 'vitest';
import samples from '../../../../app/Tests/Samples/WindowMessages.json';
import { parseNote } from './noteProtocol';
import { parseTranscript } from './transcribeProtocol';
import { parseItems } from './protocol';
import { createShell } from './shell';
import type { Transport } from './transport';

test('读后台给的图文详情：图照先后、带宽高，字照原样分行（防：字段对不上，小绿书的详情只剩一张缩略图）', () => {
  expect(parseNote(samples.note)).toEqual({
    id: 12,
    text: '周末去看海。\n第二行',
    images: [
      { src: 'himind://files/item/12/1.webp?v=9', width: 1080, height: 1440, file: '1.webp', state: 'done', live: null, video: null },
      { src: 'https://mmbiz.qpic.cn/fake/pic-2.jpg', width: 1080, height: 1440, file: '2.webp', state: 'remote', live: null, video: null },
    ],
    body: null,
    original: null,
    comments: [],
    total: null,
    video: null,
    backup: null,
  });
});

test('Instagram 几张里夹着一段视频（Instagram这条线第 03 张）：那一张带着视频，别的没有；写坏了整条读不懂（防：夹着的视频只剩一张不会动的图）', () => {
  const images = parseNote(samples.insNote)?.images;
  expect(images?.map((one) => one.video?.file ?? null)).toEqual([null, '3.mp4']);
  expect(images?.[1]).toMatchObject({ file: '2.webp', state: 'done', video: { ...samples.insNote.images[1]?.video, transcript: null } });
  expect(parseNote({ ...samples.insNote, images: [{ ...samples.insNote.images[1], video: { src: 'a' } }] })).toBeNull();
  // 没有声音的（第 07 张）写着；没写的当有声音（防：读漏了，给一颗转一回败一回的「转写」）
  expect(images?.[1]?.video?.silent).toBe(true);
  expect(parseNote(samples.xhsVideoNote)?.video?.silent).toBe(false);
});

test('哔哩哔哩的专栏（哔哩哔哩这条线第 07 张）：带着图夹在段落中间的正文，里面的地址就是那张图的；动态没有，写坏了读不懂（防：专栏的图全堆到最上面）', () => {
  const note = parseNote(samples.biliColumn);
  expect(note?.body).toBe(`## 要带的\n\n三脚架要重。\n\n![图片](${note?.images[0]?.src})\n\n快门线要带。`);
  expect(parseNote(samples.biliNote)?.body).toBeNull();
  expect(parseNote({ ...samples.biliColumn, body: 7 })).toBeNull();
});

test('哔哩哔哩转发的动态（哔哩哔哩这条线第 11 张）：带着原动态是谁哪天发的、字、图、里面那条视频；已经删了的只说一声；写坏了读不懂（防：只剩转发的那句话）', () => {
  const sample = samples.biliForward, original = parseNote(sample)?.original;
  expect(original).toMatchObject({ gone: false, name: '虚构的观星人', title: '终于能看了', text: '剪了三天', url: sample.original.url, body: null });
  expect(original?.published).toEqual(new Date('2026-11-08T12:00:00Z'));
  expect(original?.images.map((one) => one.file)).toEqual(['1.webp']);
  expect(original?.card).toMatchObject({ title: '山顶看一夜星星（延时）', duration: '03:49', cover: { file: '2.webp', width: 1280, height: 720 } });
  expect(parseNote(samples.biliForwardGone)?.original).toMatchObject({ gone: true, name: '', images: [], card: null });
  expect(parseNote(samples.biliNote)?.original).toBeNull();
  // 头像、哪天、标题、封面、时长可以没有
  const { name, text, images } = sample.original;
  expect(parseNote({ ...sample, original: { name, text, images } })?.original)
    .toMatchObject({ avatar: null, published: null, url: null, title: null, card: null });
  for (const bad of [{ name: 3 }, { images: [{}] }, { published: '不是日子' }, { card: { title: '' } }, { card: { ...sample.original.card, cover: {} } }]) {
    expect(parseNote({ ...sample, original: { ...sample.original, ...bad } }), JSON.stringify(bad)).toBeNull();
  }
});

test('图文详情里只在备份里的（待定第 163 张）：带着是哪几张、哪类、在哪个备份位置；每张图带文件名和下没下（防：只在备份里的图没处恢复）', () => {
  expect(parseNote(samples.xhsNote)?.backup).toEqual({
    folder: '收藏/小红书/虚构的博主/2026-12-15 虚构的海边日落',
    kinds: ['only'],
    images: ['1.webp'],
    videos: [],
    places: ['t7'],
    restoring: false,
    problem: null,
  });
  expect(parseNote(samples.xhsNote)?.images[0]).toMatchObject({ file: '1.webp', state: 'remote' });
  // 资料库还没记的（刚收下）不写文件名
  const fresh = { ...samples.xhsNote.images[0], file: undefined };
  expect(parseNote({ ...samples.xhsNote, images: [fresh] })?.images[0]?.file).toBeNull();
  // 备份那一项读不懂：详情照旧画，只是没有「从备份恢复」
  expect(parseNote({ ...samples.xhsNote, backup: { folder: 1 } })?.backup).toBeNull();
  for (const bad of [{ state: 'later' }, { state: undefined }, { file: '' }, { file: 3 }]) {
    expect(parseNote({ ...samples.xhsNote, images: [{ ...samples.xhsNote.images[0], ...bad }] }), JSON.stringify(bad)).toBeNull();
  }
});

test('实况图（小红书这条线第 07 张）：带会动的那一段放哪、叫什么、下没下；不是实况图是 null；写了读不懂整条读不懂（防：半截的实况标点了放不出来）', () => {
  const [plain, moving] = parseNote(samples.xhsNote)?.images ?? [];
  expect(plain?.live).toBeNull();
  expect(moving?.live).toEqual({ src: 'https://sns-bak-v1.xhscdn.com/stream/fake/live-2.mp4', file: '3.mp4', state: 'remote' });
  const image: Record<string, unknown> = { ...samples.xhsNote.images[1] };
  const live = image.live as Record<string, unknown>;
  // 资料库还没记它（刚收下）不写文件名
  expect(parseNote({ ...samples.xhsNote, images: [{ ...image, live: { ...live, file: undefined } }] })?.images[0]?.live?.file).toBeNull();
  for (const bad of [{ src: '' }, { src: 3 }, { state: 'later' }, { file: '' }]) {
    expect(parseNote({ ...samples.xhsNote, images: [{ ...image, live: { ...live, ...bad } }] }), JSON.stringify(bad)).toBeNull();
  }
  expect(parseNote({ ...samples.xhsNote, images: [{ ...image, live: 'x' }] })).toBeNull();
});

test('列表里小绿书那一行：补成图文的卡片数据（标题、列表那张缩略图、几张、没有点赞数），文章那一行照旧（防：认不出是图文，点开照原版画）', () => {
  const [item] = parseItems({ items: [samples.noteItem] }) ?? [];
  const cover = { src: 'himind://files/thumb/12/1.webp?v=9', width: 1080, height: 1440 };
  expect(item?.note).toEqual({ title: '周末', cover, count: 2, likes: null, video: null });
  expect(item?.article?.summary).toBe('周末去看海。 第二行');
});

test('几张图写错的整条读不懂；不写的不是图文；缩略图还没有时没有封面', () => {
  for (const bad of [-1, 1.5, '2', null]) expect(parseItems({ items: [{ ...samples.noteItem, note_count: bad }] })).toBeNull();
  // 0 张的是没有图的动态（哔哩哔哩）：读得懂，照图文画
  expect(parseItems({ items: [{ ...samples.noteItem, note_count: 0, media: [] }] })?.[0]?.note).toMatchObject({ count: 0, cover: null });
  const plain: Record<string, unknown> = { ...samples.noteItem };
  delete plain.note_count;
  expect(parseItems({ items: [plain] })?.[0]?.note).toBeUndefined();
  const waiting = { ...samples.noteItem, media: [{ ...samples.noteItem.media[0], thumb: null }] };
  expect(parseItems({ items: [waiting] })?.[0]?.note?.cover).toBeNull();
});

test('小红书那一行：点赞数照那一行的 stats，缩略图是原图地址；详情的评论带头像、时间、点赞数，作者回的标出来（防：卡片上没有点赞数、作者回的认不出）', () => {
  const [item] = parseItems({ items: [samples.xhsNoteItem] }) ?? [];
  const cover = { src: 'https://sns-img-qc.xhscdn.com/notes_pre_post/1040g0000000000000000001', width: 1080, height: 1350 };
  expect(item?.note).toEqual({ title: '虚构的海边日落', cover, count: 2, likes: 34000, video: null });
  const none = { pinned: false, images: [], replies: [], more: 0 };
  expect(parseNote(samples.xhsNote)?.comments).toEqual([
    { name: '看海的人', avatar: 'https://sns-avatar-qc.xhscdn.com/avatar/c1', text: '在哪个海边？', time: '2026-12-15 上海', likes: 12000, self: false, ...none },
    { name: '虚构的博主', avatar: null, text: '青岛的，傍晚去', time: '2026-12-15 上海', likes: null, self: true, ...none },
  ]);
});

test('哔哩哔哩的评论（哔哩哔哩这条线第 09 张）：一共多少条、置顶、图、回复、还有几条没存；写了读不懂的整条读不懂（防：回复当成不相干的一条，或者整块评论悄悄没了）', () => {
  const note = parseNote(samples.biliNote);
  const none = { avatar: null, likes: null, pinned: false, images: [], replies: [], more: 0 };
  const [top, second] = note?.comments ?? [];
  expect([note?.total, top?.pinned, top?.self, second?.more]).toEqual([9, true, true, 1]);
  const src = 'https://i0.hdslb.com/bfs/new_dyn/fake-reply-1.jpg';
  expect(second?.images).toEqual([{ src, width: 1200, height: 1600, file: '3.webp', state: 'remote', live: null, video: null }]);
  expect(second?.replies).toEqual([{ ...none, name: '虚构的木匠', text: '第一次做成这样很好了', time: '2026-11-09 浙江', self: true }]);
  const one = samples.biliNote.comments[1] as Record<string, unknown>;
  for (const bad of [{ pinned: 'yes' }, { more: -1 }, { images: [{ src: '' }] }, { images: 'x' }, { replies: [{ name: 1 }] }, { replies: {} }]) {
    expect(parseNote({ ...samples.biliNote, comments: [{ ...one, ...bad }] }), JSON.stringify(bad)).toBeNull();
  }
  expect(parseNote({ ...samples.biliNote, total: 'many' })).toBeNull();
});

test('小红书的视频笔记（第 06 张）：那一行当视频笔记画、带时长；详情带视频，放哪、多大、叫什么、下没下（防：卡片上没时长、详情里没有视频）', () => {
  const [item] = parseItems({ items: [samples.xhsVideoItem] }) ?? [];
  const cover = { src: 'https://sns-img-qc.xhscdn.com/notes_pre_post/1040g0000000000000000009', width: 720, height: 1280 };
  expect(item?.note).toEqual({ title: '虚构的视频笔记', cover, count: 1, likes: 34000, video: { duration: '0:15' } });
  const src = 'https://sns-bak-v1.xhscdn.com/stream/fake/hevc-720.mp4';
  const transcript = parseTranscript(samples.xhsVideoNote.video.transcript);
  expect(transcript).toMatchObject({ state: 'running', progress: 0.5 });
  expect(parseNote(samples.xhsVideoNote)?.video).toEqual({ src, width: 720, height: 1280, file: '2.mp4', state: 'remote', transcript, silent: false });
  const { transcript: _, ...fresh } = samples.xhsVideoNote.video;
  expect(parseNote({ ...samples.xhsVideoNote, video: fresh })?.video?.transcript, '没转过：不写，读成 null').toBeNull();
  expect(parseNote(samples.xhsNote)?.video).toBeNull();
  // 视频文字读不懂（小红书这条线第 08 张）也算整条读不懂
  for (const bad of [{ file: '' }, { state: 'later' }, { width: 0 }, { src: 1 }, { transcript: { state: 'done' } }]) {
    expect(parseNote({ ...samples.xhsVideoNote, video: { ...samples.xhsVideoNote.video, ...bad } }), JSON.stringify(bad)).toBeNull();
  }
});

test('网页要图文详情和样例一样（防：外框转不过去，详情等不到回话）', () => {
  const sent: unknown[] = [];
  const transport: Transport = { post: (message) => sent.push(message), listen: () => {} };
  void createShell(transport).note(12);
  // 第一条是外框一接上就说的 ready；编号是这一个外框里第几回问的
  const [, asked] = sent as { id?: number }[];
  expect({ ...asked, id: 931 }).toEqual(samples.webToShell.requestNote);
});
