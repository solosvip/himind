import { expect, test } from 'vitest';
import type { PromptMedium, PromptSegment } from '../../bridge';
import { filmOf, longText } from './filmClip';

const medium = (role: PromptMedium['role'], over: Partial<PromptMedium> = {}): PromptMedium =>
  ({ role, src: null, url: 'https://example.com/1', small: null, width: null, height: null, seconds: null, frames: [], sheet: false, ...over });
const here = { src: 'film', seconds: 10, width: 1280, height: 720, frames: [{ at: 2, src: 'a' }, { at: 7, src: 'b' }] };
const segments: PromptSegment[] = [{ start: 0, end: 4, at: 0, length: 5, line: null }, { start: 4, end: 12, at: 5, length: 5, line: null }];
const film = (media: PromptMedium[], written: PromptSegment[] = []) => filmOf({ media, segments: written });

test('一段视频连它后面的封面是一段；墙上用在电脑上的头一段（防：头一段没下载，指着放不了）', () => {
  const { clips, main, seconds } = film([medium('video'), medium('cover', { src: 'c1' }), medium('video', here), medium('cover', { src: 'c2' })]);
  expect([clips.length, main, seconds]).toEqual([2, 1, 10]);
  expect(clips.map((one) => one.cover?.src)).toEqual(['c1', 'c2']);
});

test('平台没给视频的：只有封面，不能放；多长照字里写到第几秒', () => {
  const { clips: [clip], seconds } = film([medium('cover', { src: 'c', width: 720, height: 1280 })], segments);
  expect([clip!.src, clip!.here, seconds]).toEqual([null, false, 12]);
  expect([clip!.sized, clip!.width, clip!.height]).toEqual([true, 720, 1280]);
});

test('还没下载的：照原网站的地址放，多大照封面', () => {
  const { clips: [clip] } = film([medium('video', { url: 'https://example.com/v' }), medium('cover', { width: 900, height: 900 })]);
  expect([clip!.src, clip!.here, clip!.width, clip!.height]).toEqual(['https://example.com/v', false, 900, 900]);
});

test('多长怎么写：一分钟以内写几秒，再长的写几分几秒；说不准多长的不写', () => {
  expect([0.4, 29.6, 59.4, 300].map(longText)).toEqual(['1 秒', '30 秒', '59 秒', '5:00']);
  expect(film([medium('cover', { src: 'c' })]).seconds).toBe(null);
});
