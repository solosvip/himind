import { expect, test } from 'vitest';
import { stillOf } from './filmFaces';

const frames = Array.from({ length: 6 }, (_, n) => ({ at: n * 2 + 1, src: `f${n}` }));
const cover = (width: number, height: number) => ({ src: 'c', width, height });

test('横的一张铺满；竖的并排摆三个时刻、方的两个，指着时在中间那个、头一个里放', () => {
  expect(stillOf({ cover: cover(1280, 720), frames, width: 1280, height: 720 })).toMatchObject({ panes: ['c'], stage: 0 });
  expect(stillOf({ cover: cover(720, 1280), frames, width: 720, height: 1280 })).toMatchObject({ panes: ['f1', 'f3', 'f5'], stage: 1 });
  expect(stillOf({ cover: null, frames, width: 1080, height: 1080 })).toMatchObject({ panes: ['f1', 'f4'], stage: 0 });
});

test('竖的只有一张封面：不硬铺满，交给垫虚底的那种（防：人的头和脚都裁没了）；一张画面都没有的是 null', () => {
  expect(stillOf({ cover: cover(720, 1280), frames: [], width: 720, height: 1280 })).toEqual({ panes: [], stage: 0, src: 'c', ratio: 0.5625 });
  expect([stillOf({ cover: null, frames: [], width: 16, height: 9 }), stillOf(undefined)]).toEqual([null, null]);
});
