import { describe, expect, it } from 'vitest';
import type { Item } from '../../bridge';
import { estimateProjectCard, estimateWallCard, type CardMetrics } from './cardHeight';
import { cardRatio } from './WallCard';

// 照 DESIGN.md 现在的数：标题 15/22、上空 8 下空 4，谁和什么时候那一行 20 高
const m: CardMetrics = { title: { line: 22, char: 15, above: 8, below: 4 }, meta: 20, project: { name: 20, gap: 2 } };
const fixed = 8 + 4 + 20;
const gallery = { look: 'gallery' } as const;

function card(width: number, height: number, title = '一'): Item {
  return { id: 1, lead: title, categories: [], note: { title, cover: { src: 'x', width, height }, count: 1, likes: null } } as unknown as Item;
}
const movie = { id: 2, lead: '一', categories: [], video: { title: '一', cover: null } } as unknown as Item;

describe('cardRatio', () => {
  it('竖图最高 3:4、横图最矮 4:3，中间照原图（防长图把卡片拉得老长、全景图压成一条）', () => {
    expect(cardRatio(card(300, 1200))).toBe(3 / 4);
    expect(cardRatio(card(1600, 400))).toBe(4 / 3);
    expect(cardRatio(card(1000, 1000))).toBe(1);
  });
  it('没有图时按 3:4 占位（防没图的卡片高度是 0、叠在一起）', () => {
    expect(cardRatio({ note: { title: '', cover: null, count: 0, likes: null } } as unknown as Item)).toBe(3 / 4);
  });
});

describe('estimateWallCard', () => {
  it('图按列宽放大，加一行标题、谁和什么时候那一行（防估矮了卡片刚出来时叠住下一张）', () => {
    expect(estimateWallCard(card(1000, 1000), 250, m, gallery)).toBe(250 + fixed + 22);
  });
  it('标题最多两行（防长标题估出好几行、卡片之间空出一大截）', () => {
    expect(estimateWallCard(card(1000, 1000, '很'.repeat(80)), 250, m, gallery)).toBe(250 + fixed + 44);
  });
  it('一张图都没有的：字写在图那一块里，底下只有谁和什么时候那一行（防估高了，下面空出一截）', () => {
    const title = '很'.repeat(80);
    const words = { id: 4, lead: title, categories: [], note: { title, cover: null, count: 0, likes: null, video: null } } as unknown as Item;
    expect(estimateWallCard(words, 320, m, { look: 'video' })).toBe(180 + 8 + 20);
  });
  it('视频照 16:9，竖屏的照 3:4；抖音的图文作品也照墙的比例，不照自己的图（防一排里高低不齐）', () => {
    expect(estimateWallCard(movie, 320, m, { look: 'video' })).toBe(180 + fixed + 22);
    expect(estimateWallCard(movie, 180, m, { look: 'video', tall: true })).toBe(240 + fixed + 22);
    expect(estimateWallCard(card(1000, 1000), 180, m, { look: 'video', tall: true })).toBe(240 + fixed + 22);
  });
});

describe('estimateProjectCard', () => {
  const project = (summary: string) => ({ id: 3, lead: 'tiny-lamp', categories: [], article: { title: '', summary, where: null } }) as unknown as Item;
  it('2:1 的封面、一行名字、那句话最多两行；没写简介的不留空行（防一排里下一排叠上来）', () => {
    expect(estimateProjectCard(project('一'), 300, m)).toBe(150 + fixed + 20 + 2 + 22);
    expect(estimateProjectCard(project('很'.repeat(200)), 300, m)).toBe(150 + fixed + 20 + 2 + 44);
    expect(estimateProjectCard(project(''), 300, m)).toBe(150 + fixed + 20);
  });
});
