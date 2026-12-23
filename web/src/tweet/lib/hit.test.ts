// 按意思搜命中的那一秒、行下面那句话怎么写（搜索第 07 张）
import { expect, test } from 'vitest';
import { hitLabel, hitNote, hitTime } from './hit';

test('秒数照播放条的写法：不到一小时 1:04，一小时以上 1:02:05，小数舍掉（防：写成 64 秒、或 1:4 看不懂）', () => {
  expect([hitTime(0), hitTime(9), hitTime(64), hitTime(64.9), hitTime(3725)]).toEqual(['0:00', '0:09', '1:04', '1:04', '1:02:05']);
});

test('行下面那句话：说在评论里还是这条里、是图还是视频，视频带上那一秒（防：行里没那张图，看不出为什么搜到这条）', () => {
  const base = { name: '9.webp', tile: null, thumb: null };
  expect(hitLabel({ ...base, kind: 'image', second: null, comment: true })).toBe('匹配到评论中的图片');
  expect(hitLabel({ ...base, kind: 'image', second: null, comment: false })).toBe('匹配到此收藏中的图片');
  expect(hitLabel({ ...base, kind: 'video', second: 64, comment: false })).toBe('匹配到此收藏中的视频 1:04');
  expect(hitLabel({ ...base, kind: 'video', second: null, comment: true })).toBe('匹配到评论中的视频');
});

test('配图下面那一行画什么：命中的在行里不画；不在行里的有小图画图加一句，没小图只一句（防：画了一行却没估高，压到下一行）', () => {
  const hit = { kind: 'image' as const, name: '9.webp', second: null, comment: true };
  expect(hitNote({ ...hit, tile: 2, thumb: 't.webp' })).toBeNull();
  expect(hitNote({ ...hit, tile: null, thumb: 't.webp' })).toBe('thumb');
  expect(hitNote({ ...hit, tile: null, thumb: null })).toBe('text');
  expect(hitNote(undefined)).toBeNull();
});
