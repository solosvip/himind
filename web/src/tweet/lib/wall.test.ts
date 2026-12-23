import { describe, expect, it } from 'vitest';
import { wallOf } from './wall';

const size = (width: number, height: number) => ({ width, height });
const wide = size(1600, 900);
const phone = size(1170, 2532);

describe('wallOf', () => {
  it('一张：照它自己的比例铺满；比方形还高的裁到方（防一张长截图占满一屏）', () => {
    expect(wallOf([size(1200, 800)])).toEqual({ kind: 'one', ratio: 1.5 });
    expect(wallOf([size(3000, 600)])).toEqual({ kind: 'one', ratio: 5 });
    expect(wallOf([phone])).toEqual({ kind: 'one', ratio: 1 });
  });

  it.each([[0, 800], [1200, 0], [0, 0]])('尺寸 %i×%i 不知道的照 16:9 占位（防算出无穷大）', (width, height) => {
    expect(wallOf([size(width, height)])).toEqual({ kind: 'one', ratio: 16 / 9 });
  });

  it('两张手机截图：并成一排占满，整排最高到方；各占的宽和它们的比例一样', () => {
    const wall = wallOf([phone, phone]);
    expect(wall).toMatchObject({ kind: 'row', ratio: 1 });
    expect(wall?.kind === 'row' && wall.shares[0] === wall.shares[1]).toBe(true);
  });

  it('一横一竖、两张方的、四张竖的：一样高的一排，整排的比例就是各张加起来', () => {
    expect(wallOf([size(800, 800), size(800, 1000)])).toEqual({ kind: 'row', ratio: 1.8, shares: [1, 0.8] });
    expect(wallOf([size(500, 500), size(500, 500)])?.kind).toBe('row');
    expect(wallOf([phone, phone, phone, phone])?.kind).toBe('row');
  });

  it('横图几张、五张以上：左右滑；第一张最宽八成八、右边露得出下一张，加起来一定超过一栏', () => {
    for (const media of [[wide, wide], [wide, phone, wide], Array.from({ length: 13 }, () => phone), [size(3000, 500), size(3000, 500)]]) {
      const wall = wallOf(media);
      if (wall?.kind !== 'slide') throw new Error(`该左右滑的排成了 ${wall?.kind}`);
      expect(wall.widths[0]).toBeLessThanOrEqual(0.88 + 1e-9);
      expect(wall.widths.reduce((a, b) => a + b, 0)).toBeGreaterThan(1.05);
      expect(wall.widths).toHaveLength(media.length);
      expect(1 / wall.ratio).toBeLessThanOrEqual(0.82 + 1e-9);
    }
  });

  it('没有图不占位', () => {
    expect(wallOf([])).toBeNull();
  });
});
