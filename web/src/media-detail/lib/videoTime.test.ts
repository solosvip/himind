import { describe, expect, it } from 'vitest';
import { seconds, timedUrl } from './videoTime';

describe('seconds', () => {
  it('分:秒 和 时:分:秒 都认', () => {
    expect(seconds('01:05')).toBe(65);
    expect(seconds('1:02:03')).toBe(3723);
    expect(seconds('0:00')).toBe(0);
  });
});

describe('timedUrl', () => {
  it('YouTube 写 t=65s，哔哩哔哩写 t=65（防点了文字稿还是从头放）', () => {
    expect(timedUrl('https://www.youtube.com/watch?v=abc', 'youtube', 65)).toBe('https://www.youtube.com/watch?v=abc&t=65s');
    expect(timedUrl('https://www.bilibili.com/video/av1', 'bili', 65)).toBe('https://www.bilibili.com/video/av1?t=65');
  });
  it('抖音不认网址里的时间、第 0 秒、没有网址：照原样', () => {
    expect(timedUrl('https://www.douyin.com/video/1', 'douyin', 65)).toBe('https://www.douyin.com/video/1');
    expect(timedUrl('https://www.youtube.com/watch?v=abc', 'youtube', 0)).toBe('https://www.youtube.com/watch?v=abc');
    expect(timedUrl('', 'youtube', 65)).toBe('');
  });
});
