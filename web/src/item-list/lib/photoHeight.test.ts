// 图片墙一张卡片多高（电脑上的文件第 02 张）：原图比例、不裁，太扁的垫高，搜索时多一行文件名
import { describe, expect, test } from 'vitest';
import type { Item } from '../../bridge';
import { estimatePhoto, photoRatio } from './photoHeight';

const of = (width: number, height: number) => ({ media: [{ kind: 'image', width, height, thumb: null }] }) as unknown as Item;
const m = { min: 44, name: 22 };

describe('图片墙的高', () => {
  test('照原图比例：竖的高、横的矮，长截图不夹（防：和图文卡片一样夹在 3:4～4:3，长图被裁）', () => {
    expect(estimatePhoto(of(1200, 1600), 300, m, false)).toBe(400);
    expect(estimatePhoto(of(900, 4200), 300, m, false)).toBe(1400);
  });

  test('特别扁的垫到能点的高（防：全景图扁成一条线点不着）', () => {
    expect(estimatePhoto(of(4000, 300), 250, m, false)).toBe(44);
  });

  test('搜索时多一行文件名', () => {
    expect(estimatePhoto(of(100, 100), 250, m, true)).toBe(272);
  });

  test('还不知道多大的当正方形（防：高算成 0 或无穷大）', () => {
    expect(photoRatio(of(0, 0))).toBe(1);
    expect(photoRatio({ media: [] } as unknown as Item)).toBe(1);
  });
});
