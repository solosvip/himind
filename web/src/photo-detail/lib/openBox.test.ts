import { describe, expect, it } from 'vitest';
import { openBox } from './openBox';

// 1440×900 的窗口、侧栏开着：左右各让 28，上面让开工具栏，底下让开那一条
const area = { x: 36, y: 90, w: 1088, h: 738 };
const at = (w: number, h: number, where = area) => openBox({ w, h }, where);
const bottom = (box: { y: number; h: number }) => box.y + box.h;

describe('图片墙上点开一张画多大', () => {
  it('横的顶到左右、竖的顶到上下，都在正中，不裁', () => {
    expect(at(2560, 1440)).toEqual({ x: 36, y: 153, w: 1088, h: 612 });
    const tall = at(1200, 1600);
    expect(tall).toEqual({ x: 303, y: 90, w: 554, h: 738 });
    expect(tall.along).toBeUndefined();
  });

  it('两边留白一样宽、全是整数点（防：差半个点，边糊、看着偏）', () => {
    for (const size of [[1000, 1000], [1601, 1200], [733, 1301], [3024, 4032], [1170, 2100]] as const) {
      for (const where of [area, { x: 20, y: 90, w: 1383, h: 737 }, { x: 20, y: 90, w: 464, h: 241 }]) {
        const box = at(size[0], size[1], where);
        expect([box.x, box.y, box.w, box.h].every(Number.isInteger)).toBe(true);
        expect(box.x - where.x).toBe(where.x + where.w - box.x - box.w);
        expect(box.y - where.y).toBe(bottom(where) - bottom(box));
        expect(Math.abs(Math.log(box.w / box.h / (size[0] / size[1])))).toBeLessThan(0.02);
      }
    }
  });

  it('原图不大：最多放到两倍（防：一张小图撑满窗口，糊成一片）', () => {
    expect(at(500, 340)).toMatchObject({ w: 1000, h: 680 });
    expect(at(490, 200)).toMatchObject({ w: 980, h: 400 });
  });

  it('长截图照看得清字的宽，放不下的往下滚；放得下的整张露着', () => {
    expect(at(900, 4200)).toEqual({ x: 355, y: 90, w: 450, h: 738, along: 'y' });
    expect(at(300, 3000)).toMatchObject({ w: 390, along: 'y' });
    expect(at(4000, 30000)).toMatchObject({ w: 880, along: 'y' });
    // 手机截屏一屏多一点：窗口高时整张放得下，不用滚
    expect(at(1170, 2800, { x: 20, y: 90, w: 1900, h: 1500 }).along).toBeUndefined();
  });

  it('特别扁的照看得清的高、往右划；只宽出一点点的整张放进来', () => {
    expect(at(4000, 600)).toEqual({ x: 36, y: 309, w: 1088, h: 300, along: 'x' });
    const near = at(2200, 340);
    expect(near.along).toBeUndefined();
    expect(near.w).toBe(1088);
  });

  it('很小的图不放大，四周垫一块底（防：图标大小的图拉得很糊）', () => {
    const box = at(120, 80);
    expect(box).toMatchObject({ w: 1088, h: 738 });
    expect(box.inner).toMatchObject({ w: 120, h: 80, x: 484, y: 329 });
  });

  it('不知道原图多大：先照正方形摆，装好了再算', () => {
    expect(at(0, 0)).toMatchObject({ w: 738, h: 738 });
  });
});
