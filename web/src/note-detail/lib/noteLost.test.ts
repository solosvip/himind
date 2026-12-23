import { describe, expect, it } from 'vitest';
import { lostLabel } from './noteLost';

describe('图文详情里打不开的图、视频写什么（待定第 163 张）', () => {
  it('原网站的写原图、原视频拿不到了；本机的只在备份里时写本机文件已丢失；本机的、备份里也没有不画（防：本机图偶尔没读出来，说成原网站拿不到了）', () => {
    expect(lostLabel('image', { src: 'https://sns-img-qc.xhscdn.com/a', state: 'remote' }, false)).toBe('原图已不可访问');
    expect(lostLabel('image', { src: 'https://sns-img-qc.xhscdn.com/a', state: 'pending' }, true)).toBe('原图已不可访问');
    expect(lostLabel('video', { src: 'himind://files/item/7/2.mp4?v=1', state: 'gone' }, false)).toBe('原视频已不可访问');
    expect(lostLabel('image', { src: 'himind://files/item/7/1.webp?v=1', state: 'done' }, true)).toBe('本机文件已丢失');
    expect(lostLabel('image', { src: 'himind://files/item/7/1.webp?v=1', state: 'done' }, false)).toBeUndefined();
    expect(lostLabel('image', { src: 'himind://files/local/7?v=1', state: 'done' }, true, true)).toBe('本机文件已损坏');
  });
});
