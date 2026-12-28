import { describe, expect, it } from 'vitest';
import { growTree } from './grow';
import { hexInk, inksFrom, pictureOf } from './picture';
import { SINCE, testTree, TODAY } from './testTree';

const TOKENS: Record<string, string> = {
  'c-kb-ink': '#26332B',
  'c-kb-silk-1': '#527253',
  'c-kb-silk-2': '#74AB3C',
  'c-kb-silk-3': '#7FBD2E',
  'c-kb-leaf-1': '#56745F',
  'c-kb-leaf-2': '#6C9367',
  'c-kb-leaf-3': '#84B255',
  'c-kb-leaf-4': '#97D046',
  'c-text-3': '#AEAEB2',
  'c-kb-red': '#B23A24',
  'c-block': ' #FFFFFF ',
};
const inks = inksFrom((token) => TOKENS[token] ?? '');
const measure = (text: string, size: number) => text.length * size;
const grown = growTree(testTree({ trunks: [3, 3], topics: [5, 7], heaps: 6 }), { width: 1440, height: 900 }, measure, SINCE);
const picture = pictureOf(grown, inks, TODAY);

describe('读令牌里的颜色', () => {
  it('「#RRGGBB」读成红绿蓝，前后有空格也认', () => {
    expect(hexInk(' #97D046 ')).toEqual([151, 208, 70]);
    expect(inks.paper).toEqual([255, 255, 255]);
  });

  it('打包压短的三位写法照样读对', () => {
    expect(hexInk('#fff')).toEqual([255, 255, 255]);
    expect(hexInk('#1a2')).toEqual([17, 170, 34]);
  });

  it('别的写法、没有这个令牌：当场报错，不画成黑的', () => {
    expect(() => hexInk('rgb(0,0,0)')).toThrow();
    expect(() => inksFrom(() => '')).toThrow();
  });
});

describe('一幕', () => {
  it('每根线、每片叶子、每个点都画上', () => {
    expect(picture.strands).toHaveLength(grown.strands.length);
    expect(picture.leaves).toHaveLength(grown.stems.flatMap((stem) => stem.leaves).length);
    expect(picture.dots).toHaveLength(grown.soil.dots.length);
  });

  it('最近更新的线最亮、最粗，画在最后（盖在老线上头）', () => {
    const widths = picture.strands.map((strand) => strand.width);
    expect([...widths].sort((a, b) => a - b)).toEqual(widths);
    const bright = picture.strands.filter((strand) => strand.ink === inks.silk[2]).map((strand) => strand.key);
    expect(new Set(bright)).toEqual(new Set(grown.strands.filter((strand) => strand.fresh).map((strand) => strand.key)));
  });

  it('叶子长在它那根茎上，一片一片往上', () => {
    for (const stem of grown.stems) {
      for (const leaf of stem.leaves) {
        const drawn = picture.leaves.find((one) => one.key === leaf.key)!;
        expect([drawn.x, drawn.y]).toEqual([stem.x, stem.y - leaf.up]);
      }
    }
  });

  it('还没归类的画成空心，归了类的实心', () => {
    const hollow = picture.dots.filter((dot) => dot.edge);
    expect(hollow).toHaveLength(grown.soil.dots.filter((dot) => !dot.used).length);
    expect(hollow.every((dot) => dot.fill === inks.paper)).toBe(true);
  });
});
