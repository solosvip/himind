import { describe, expect, it } from 'vitest';
import { imageSrc, lostLabel, viewImage } from './noteLost';

const here = { backup: null };
const copy = { folder: '收藏/小红书/编的', kinds: ['broken' as const], images: [], videos: [], places: [], restoring: false, problem: null };

describe('图文详情里打不开的图、视频写什么（待定第 163 张）', () => {
  it('原网站的写原图、原视频拿不到了；本机的只在备份里时写本机文件已丢失；本机的、备份里也没有不画（防：本机图偶尔没读出来，说成原网站拿不到了）', () => {
    expect(lostLabel('image', { src: 'https://sns-img-qc.xhscdn.com/a', state: 'remote' }, false, here)).toBe('原图已不可访问');
    expect(lostLabel('image', { src: 'https://sns-img-qc.xhscdn.com/a', state: 'pending' }, true, here)).toBe('原图已不可访问');
    expect(lostLabel('video', { src: 'himind://files/item/7/2.mp4?v=1', state: 'gone' }, false, here)).toBe('原视频已不可访问');
    expect(lostLabel('image', { src: 'himind://files/item/7/1.webp?v=1', state: 'done' }, true, here)).toBe('本机文件已丢失');
    expect(lostLabel('image', { src: 'himind://files/item/7/1.webp?v=1', state: 'done' }, false, here)).toBeUndefined();
    expect(lostLabel('image', { src: 'himind://files/local/7?v=1', state: 'done' }, true, { backup: { ...copy, damaged: true } })).toBe('本机文件已损坏');
  });
});

describe('原地址几天就失效的来源（Instagram这条线第 04 张）', () => {
  const image = { src: 'https://scontent.example.com/a.jpg?oe=1', width: 3, height: 4, file: '2.webp', state: 'gone' as const, live: null, video: null };
  const ins = { item: 7, backup: null, expires: true };

  it('没下载、过了期的写「未下载，原地址已失效」，不再去要（防：写成原图已不可访问，看不出是自己没下载）', () => {
    expect(lostLabel('image', image, false, ins)).toBe('未下载，原地址已失效');
    expect(lostLabel('video', { src: image.src, state: 'gone' }, false, ins)).toBe('未下载，原地址已失效');
    expect(imageSrc(image, ins)).toBeNull();
    expect(viewImage(image, '名字', ins)).toMatchObject({ src: null, lost: '未下载，原地址已失效', file: { item: 7, name: '2.webp', state: 'gone' } });
  });

  it('还没过期的照旧从原网站看，打不开写原图已不可访问（防：断了网也说成地址失效）；别的来源不变', () => {
    const fresh = { ...image, state: 'remote' as const };
    expect(imageSrc(fresh, ins)).toBe(image.src);
    expect(lostLabel('image', fresh, false, ins)).toBe('原图已不可访问');
    expect(imageSrc(image, { item: 7, backup: null })).toBe(image.src);
    expect(viewImage(image, '名字', { item: 7, backup: null })).not.toHaveProperty('lost');
  });
});
