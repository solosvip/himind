import { expect, test } from 'vitest';
import type { Comment, Detail, DetailMedium, Post } from '../../bridge';
import { detailVideos, videoName } from './detailVideos';

const video = (file: string, number: number | null = null): DetailMedium => ({
  kind: 'video',
  width: 1280,
  height: 720,
  src: null,
  state: 'remote',
  error: null,
  link: null,
  file: null,
  video: { file, src: null, state: 'remote', error: null, lines: 720, qualities: [], transcript: null, number },
});
const image: DetailMedium = { ...video('x'), kind: 'image', video: null };
const post = (media: DetailMedium[], more: Partial<Post> = {}): Post => ({
  id: '1',
  url: 'https://x.com/a/status/1',
  authorHandle: 'a',
  authorName: 'a',
  avatar: null,
  text: '',
  publishedAt: null,
  stats: null,
  media,
  quote: null,
  article: null,
  ...more,
});
const detail = (root: Post, thread: Post[] = [], comments: Comment[] = []): Detail => ({
  id: 1, source: 'x', url: '', savedAt: new Date(0), file: '', root, thread, comments, backup: null,
});
const files = (one: Detail) => detailVideos(one).map((video) => video.file);

test('列第一条、推文串、评论里（连回复）的视频，长文的封面和插图也算；图不算（防：「视频文字」那一行少了哪个视频，或多出图片的胶囊）', () => {
  const article = { title: '长文', cover: video('3.mp4', 3), blocks: [{ kind: 'media' as const, medium: video('4.mp4', 4) }, { kind: 'divider' as const }] };
  const reply: Comment = { post: post([video('7.mp4', 7)]), byAuthor: false, replies: [] };
  const got = detail(post([video('1.mp4', 1), image]), [post([video('2.mp4', 2)], { article })], [{ post: post([video('6.mp4', 6)]), byAuthor: true, replies: [reply] }]);
  expect(files(got)).toEqual(['1.mp4', '2.mp4', '3.mp4', '4.mp4', '6.mp4', '7.mp4']);
});

test('引用的那条里的视频不列（它画成小网格，以前也没有转文字）', () => {
  expect(files(detail(post([], { quote: post([video('5.mp4', 1)]) })))).toEqual([]);
});

test('照后台数的第几个排，同一个视频只列一回（防：胶囊的先后和 内容.md 里「第 2 个视频」对不上）', () => {
  expect(files(detail(post([video('9.mp4', 2), video('8.mp4', 1)]), [post([video('8.mp4', 1)])]))).toEqual(['8.mp4', '9.mp4']);
});

test('导出视频起的名字照它所在那条推文：「@账号 发布日期」，一条里几个视频加第几个；找不到写「视频」（防：导出来的名字是别人的、几个视频重名）', () => {
  const day = new Date(2026, 9, 22, 12);
  const reply: Comment = { post: post([video('7.mp4', 7)], { authorHandle: 'bob', publishedAt: day }), byAuthor: false, replies: [] };
  const root = post([video('1.mp4', 1), image, video('2.mp4', 2)], { authorHandle: 'amu', publishedAt: day });
  const got = detail(root, [], [{ post: post([]), byAuthor: true, replies: [reply] }]);
  expect(videoName(got, '2.mp4')).toBe('@amu 2026-10-22 2');
  expect(videoName(got, '7.mp4')).toBe('@bob 2026-10-22');
  expect(videoName(detail(post([video('1.mp4')], { authorHandle: '' })), '1.mp4')).toBe('视频');
  expect(videoName(got, '9.mp4')).toBe('视频');
  expect(videoName(null, '1.mp4')).toBe('视频');
});
