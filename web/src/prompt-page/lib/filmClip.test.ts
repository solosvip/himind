import { expect, test } from 'vitest';
import type { PromptMedium, PromptSegment } from '../../bridge';
import { filmOf } from './filmClip';

const medium = (role: PromptMedium['role'], over: Partial<PromptMedium> = {}): PromptMedium =>
  ({ role, src: null, url: 'https://example.com/1', small: null, width: null, height: null, seconds: null, frames: [], sheet: false, ...over });
const here = { src: 'film', seconds: 10, width: 1280, height: 720, frames: [{ at: 2, src: 'a' }, { at: 7, src: 'b' }] };
const segments: PromptSegment[] = [{ start: 0, end: 4, at: 0, length: 5 }, { start: 4, end: 12, at: 5, length: 5 }];
const film = (media: PromptMedium[], written: PromptSegment[] = []) => filmOf({ media, segments: written });

test('一段视频连它后面的封面是一段；墙上用在电脑上的头一段（防：头一段没下载，整条摊不成胶片）', () => {
  const { clips, main, strip, lay } = film([medium('video'), medium('cover', { src: 'c1' }), medium('video', here), medium('cover', { src: 'c2' })]);
  expect([clips.length, main, strip, lay]).toEqual([2, 1, true, 10]);
  expect(clips.map((one) => one.cover?.src)).toEqual(['c1', 'c2']);
});

test('平台没给视频的：只有封面，不能放；多长照字里写到第几秒', () => {
  const { clips: [clip], strip, seconds } = film([medium('cover', { src: 'c', width: 720, height: 1280 })], segments);
  expect([clip!.src, clip!.here, strip, seconds]).toEqual([null, false, false, 12]);
  expect([clip!.sized, clip!.width, clip!.height]).toEqual([true, 720, 1280]);
});

test('还没下载的：照原网站的地址放，多大照封面', () => {
  const { clips: [clip], strip } = film([medium('video', { url: 'https://example.com/v' }), medium('cover', { width: 900, height: 900 })]);
  expect([clip!.src, clip!.here, strip, clip!.width, clip!.height]).toEqual(['https://example.com/v', false, false, 900, 900]);
});

test('占多宽：照字里写的长短，没写的先占十五秒；再短也放得下名字', () => {
  const lay = (...asked: Parameters<typeof film>) => film(...asked).lay;
  expect([lay([], segments), lay([]), lay([medium('reference')]), lay([medium('video', { ...here, seconds: 2 })])]).toEqual([12, 15, 15, 5]);
});
