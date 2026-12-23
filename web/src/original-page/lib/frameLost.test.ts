import { describe, expect, it } from 'vitest';
import { lostList, lostName, lostRatio } from './frameLost';

const folder = 'himind://page/3/%E5%9B%BE%E7%89%87/';

describe('原版里只在备份里的图（待定第 154 张）', () => {
  it('认得出「图片」文件夹里的名字（防：中文名、带问号的地址认不出，那一张不占位）', () => {
    expect(lostName(`${folder}3.webp`, folder)).toBe('3.webp');
    expect(lostName(`${folder}%E5%8D%81.jpg`, folder)).toBe('十.jpg');
    expect(lostName(`${folder}3.webp?x=1#y`, folder)).toBe('3.webp');
  });

  it('不是「图片」文件夹里的不认（防：原地址的图、别的文件夹里的、往外跳的路径被当成丢了的）', () => {
    for (const src of ['https://mmbiz.qpic.cn/a.jpg', 'himind://page/3/a.webp', `${folder}a/b.webp`, folder, `${folder}%E5%8D`, '']) {
      expect(lostName(src, folder)).toBeNull();
    }
  });

  it('占位照原图的比例（防：没有比例的占成一条线，取回来时下面的字整块往下跳）', () => {
    expect(lostRatio({ ratio: '1.5', width: null, height: null })).toBe(1.5);
    expect(lostRatio({ ratio: null, width: '800', height: '600' })).toBe(0.75);
    expect(lostRatio({ ratio: 'abc', width: '0', height: '600' })).toBeCloseTo(4 / 3);
    expect(lostRatio({ ratio: '-1', width: null, height: null })).toBeCloseTo(4 / 3);
  });

  it('外面给的名单写错了不理（防：漏网的东西塞一大串、塞空名字、塞一个超长的地址）', () => {
    const links = { '4.webp': 'https://mmbiz.qpic.cn/a.jpg' };
    expect(lostList(['3.webp', '4.webp'], links)).toEqual({ names: ['3.webp', '4.webp'], links });
    expect(lostList([], {})).toEqual({ names: [], links: {} });
    for (const value of [null, 'a', [3], [''], ['x'.repeat(256)], Array.from({ length: 1001 }, () => 'a')]) {
      expect(lostList(value, {})).toBeNull();
    }
    for (const value of [null, [], 'a', { '4.webp': 3 }, { '': 'a' }, { a: 'x'.repeat(2049) }]) {
      expect(lostList(['4.webp'], value)).toBeNull();
    }
  });
});
