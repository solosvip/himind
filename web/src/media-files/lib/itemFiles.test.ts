// 后台没回时照列表猜这几条的图片视频（下载与导出第 03 张）：缩略图是本机的算存好了，原网站的算没下，拿不到的算原网站没有了；
// YouTube 的缩略图是封面，视频导出时才现下（YouTube这条线第 09 张），和后台一样算一个只能导出的视频（防：菜单照猜的写出「下载全部视频」）。
import { expect, test } from 'vitest';
import type { Item } from '../../bridge';
import { guessFiles } from './itemFiles';

const item = (source: string, media: Item['media']) => ({ id: 1, source, media, read: false, starred: false }) as unknown as Item;
const video = (thumb: string | null) => ({ kind: 'video' as const, width: 1280, height: 720, thumb });

test('照列表猜：本机的算存好、原网站的算没下、拿不到的算没有了；YouTube 的封面不算，算一个只能导出的视频', () => {
  const tweet = item('x', [video('himind://files/item/1/1.webp'), { ...video('https://pbs.twimg.com/1.jpg'), kind: 'image' }, video(null)]);
  expect(guessFiles([tweet])).toEqual({
    images: { done: 0, waiting: 0, failed: 0, remote: 1, gone: 0, exportOnly: 0 },
    videos: { done: 1, waiting: 0, failed: 0, remote: 0, gone: 1, exportOnly: 0 },
  });
  const youtube = item('youtube', [video('https://i.ytimg.com/vi/a/maxresdefault.jpg')]);
  expect(guessFiles([youtube, youtube]).videos).toEqual({ done: 0, waiting: 0, failed: 0, remote: 0, gone: 0, exportOnly: 2 });
});

test('电脑上拖进来的不算有下载的东西（防：后台答得慢时菜单冒出「删除已下载的视频」）', () => {
  const local = [item('video', [video('himind://files/thumb/1/1.webp')]), item('image', [{ ...video('himind://files/thumb/2/1.webp'), kind: 'image' }])];
  const none = { done: 0, waiting: 0, failed: 0, remote: 0, gone: 0, exportOnly: 0 };
  expect(guessFiles(local)).toEqual({ images: none, videos: none });
});
