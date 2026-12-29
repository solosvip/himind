import { expect, test } from 'vitest';
import type { Shot } from './pictureRows';
import { filmSizes, mostWords, unfoldSizes } from './unfoldSizes';

const space = { pad: 32, thumbs: 64 };
const spaces = { pad: 32, least: 56, most: 144, bare: 8, above: 12, bar: 44 };
const film = (width: number, height: number) => ({ width, height, src: 'film', frames: ['a'] });
const shot = (fullWidth: number, fullHeight: number): Shot =>
  ({ small: null, full: null, width: fullWidth, height: fullHeight, fullWidth, fullHeight, sheet: false });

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

test('有画面的，字最多撑到一处；没有画面的能占满眼前这一屏（防：很长的字挤在左边一栏里滚，右边空着一大片）', () => {
  expect(mostWords(1159, 32, false, false)).toBe(640);
  expect(mostWords(1159, 32, false, true)).toBe(1159 - 64 - 72);
  expect(mostWords(1159, 32, true, false)).toBe(480);
  expect(mostWords(400, 32, true, true)).toBe(480);
});

test('视频：画面、底下那条胶片、播放那一行一起占满眼前这一屏，照它自己的比例；字那一栏的宽一直留着', () => {
  for (const [w, h] of [[1280, 720], [720, 1280], [2100, 900]] as const) {
    const { width, height, under, gap } = filmSizes(film(w, h), 1730, 1159, spaces);
    expect(height + under).toBeLessThanOrEqual(1159 - 2 * spaces.pad);
    expect(width / height).toBeCloseTo(w / h, 1);
    expect(1730 - width - gap).toBeGreaterThanOrEqual(480);
  }
});

test('没有一格格画面的，底下只留一条细的；没有视频的没有那条、没有播放那一行', () => {
  expect(filmSizes({ ...film(1280, 720), frames: [] }, 1730, 1159, spaces).track).toBe(spaces.bare);
  expect(filmSizes({ ...film(1280, 720), src: null, frames: [] }, 1730, 1159, spaces).under).toBe(0);
});
