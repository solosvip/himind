import { expect, test } from 'vitest';
import type { Shot } from './pictureRows';
import { unfoldSizes } from './unfoldSizes';

const space = { pad: 32, thumbs: 64 };
const shot = (fullWidth: number, fullHeight: number): Shot => ({ small: null, full: null, width: fullWidth, height: fullHeight, fullWidth, fullHeight });

test('画面最多占满眼前这一屏，字那一栏的宽一直留着', () => {
  for (const [width, view] of [[1786, 1159], [1144, 830], [860, 700]] as const) {
    const { shots: [tall], lane, gap } = unfoldSizes([shot(1600, 2400)], width, view, space);
    expect(tall!.height).toBeLessThanOrEqual(view - 2 * space.pad);
    expect(lane).toBe(tall!.width);
    expect(width - lane - gap).toBeGreaterThanOrEqual(340);
  }
});

test('几张图：各按自己的比例，那一栏照最宽的留着，字不挪；差一点点的当一样大，换看时不抖', () => {
  const { shots, lane, under } = unfoldSizes([shot(1080, 603), shot(1080, 589), shot(900, 1200)], 1786, 1159, space);
  expect(shots[0]).toEqual(shots[1]);
  expect(shots[2]!.width / shots[2]!.height).toBeCloseTo(0.75, 1);
  expect(lane).toBe(shots[0]!.width);
  expect(under).toBe(space.thumbs);
});

test('小图不硬撑大（防：一张小图放得发糊）；窄得摆不下两栏的，图在上、字在下', () => {
  expect(unfoldSizes([shot(400, 300)], 1786, 1159, space).shots[0]!.width).toBe(500);
  const narrow = unfoldSizes([shot(1600, 900)], 464, 700, space);
  expect([narrow.stacked, narrow.lane, narrow.shots[0]!.width]).toEqual([true, 464, 464]);
});
