import { describe, expect, test } from 'vitest';
import type { PromptMedium } from '../../bridge';
import { filmOf } from './filmClip';
import { filmRows, linesOf, partAt, scaleOf, shotsFor, spotAt, timeIn } from './filmRows';

const space = { gutter: 24, cut: 4, foot: 36 }, WALL = 1730;
const medium = (role: PromptMedium['role'], over: Partial<PromptMedium>): PromptMedium =>
  ({ role, src: 'one', url: null, small: null, width: 1280, height: 720, seconds: null, frames: [], sheet: false, ...over });
/** 一条有画面的：多长，各段到第几秒 */
function strip(seconds: number, ...ends: number[]) {
  const segments = ends.map((end, k) => ({ start: ends[k - 1] ?? 0, end, at: k, length: 1 }));
  const prompt = { text: '字'.repeat(ends.length), segments, media: [medium('video', { seconds, frames: [{ at: 1, src: 'a' }] })] };
  return { film: filmOf(prompt), prompt };
}
/** 一条没有画面的：各段多少个字 */
function bare(...long: number[]) {
  const segments = long.length > 1 ? long.map((length, k) => ({ start: k * 5, end: k * 5 + 5, at: long.slice(0, k).reduce((a, b) => a + b, 0), length })) : [];
  const prompt = { text: '字'.repeat(long.reduce((a, b) => a + b, 0)), segments, media: [medium('cover', {})] };
  return { film: filmOf(prompt), prompt };
}
const right = (one: { x: number; w: number }) => one.x + one.w;

test('一行三十秒，窄的十五秒、十秒；五秒正好一格 16:9', () => {
  for (const [width, row] of [[WALL, 30], [1088, 15], [464, 10]] as const) {
    const scale = scaleOf(width, space);
    expect([scale.row, Math.round(scale.second * row - space.gutter)]).toEqual([row, width]);
    expect((scale.second * 5) / scale.high).toBeCloseTo(16 / 9, 1);
  }
});

test('剩的地方，后面有放得下的就提上来，一条不少；一行差一点满的撑满右边，太空的不硬撑', () => {
  const rows = filmRows([20, 15, 10, 15, 5].map((seconds) => strip(seconds)), WALL, space);
  expect(rows.map((one) => one.order)).toEqual([[0, 2], [1, 3], [4]]);
  expect(rows.map((one) => right(one.boxes.at(-1)!) === WALL)).toEqual([true, true, false]);
  expect(rows[2]!.boxes[0]!.w).toBeLessThan(300);
});

describe('一条折成几行', () => {
  test('断在最靠近一半的分段处，每行都顶到右边；没分段的断在正中（防：一段字的画面被劈成两半）', () => {
    const at = (one: ReturnType<typeof strip>) => linesOf(one.film, one.prompt, WALL, WALL, space);
    const street = at(strip(58, 8, 16, 25, 34, 43, 51, 58));
    expect(street.map((one) => one.parts.map((part) => part.to))).toEqual([[8, 16, 25], [34, 43, 51, 58]]);
    expect(street.map((one) => right(one.parts.at(-1)!))).toEqual([WALL, WALL]);
    expect(at(strip(58)).map((one) => one.parts.map((part) => [part.from, part.to]))).toEqual([[[0, 29]], [[29, 58]]]);
  });

  test('只多出一点点的不为它折行', () => {
    const { film, prompt } = strip(30.5);
    expect(linesOf(film, prompt, WALL, WALL, space)).toHaveLength(1);
  });
});

describe('没有画面的：封面后面接着各段的字', () => {
  const looks = (one: ReturnType<typeof bare>, own = WALL) =>
    linesOf(one.film, one.prompt, own, WALL, space).map((line) => line.parts.map((part) => part.beat ?? part.look));

  test('没分段的只排一行；头一段再长也在封面旁边写起（防：封面右边空着，字全掉到下一行）', () => {
    expect(looks(bare(2400))).toEqual([['cover', 'words']]);
    expect(looks(bare(1200, 20, 20))).toEqual([['cover', 0], [1, 2]]);
  });

  test('和别的并排的不折行；铺满它那一行，谁也不压着谁', () => {
    expect(looks(bare(1200, 20, 20), 800)).toEqual([['cover', 0, 1, 2]]);
    const { film, prompt } = bare(60, 200, 90), [line] = linesOf(film, prompt, 800, WALL, space);
    line!.parts.forEach((part, k) => k && expect(part.x - right(line!.parts[k - 1]!)).toBe(space.cut));
    expect(right(line!.parts.at(-1)!)).toBe(800);
  });
});

test('连封面都没有的：一条一栏，栏一样宽，字多的多占一栏，窄了只剩一栏（防：一篇一百条都没画面的，宽的宽窄的窄，一条占一整行）', () => {
  const words = (...long: number[]) => {
    const { prompt } = bare(...long), its = { ...prompt, media: [] };
    return { film: filmOf(its), prompt: its };
  };
  const widths = (width: number, ...some: ReturnType<typeof words>[]) => filmRows(some, width, space).map((row) => row.boxes.map((one) => one.w));
  const near = (some: number[], want: number) => some.every((one) => Math.abs(one - want) <= 1);
  const [first, last] = widths(WALL, words(40), words(200), words(60, 30), words(90), words(40));
  expect([first!.length, near(first!, 414), last!.length, near(last!, 414)]).toEqual([4, true, 1, true]);
  // 段多的、字多的占两栏；不分段的字再多也只占两栏
  expect(widths(WALL, words(60, 200, 90), words(4000)).map((some) => near(some, 853))).toEqual([true]);
  expect(widths(464, words(40), words(4000))).toEqual([[464], [464]]);
});

test('指着胶片的一处是第几秒，和白线画在哪，来回是同一处', () => {
  const { film, prompt } = strip(58, 8, 16, 25, 34, 43, 51, 58), lines = linesOf(film, prompt, WALL, WALL, space), { high } = scaleOf(WALL, space);
  for (const line of [0, 1]) {
    for (const x of [0, 10, 333, 700, 1100, 1729]) {
      const spot = spotAt(lines, timeIn(partAt(lines, high, space.cut, x, line * (high + space.cut) + 20), x));
      expect(spot.line).toBe(line);
      expect(Math.abs(spot.x - x)).toBeLessThanOrEqual(space.cut);
    }
  }
});

test('一截摆得下几格，就从它自己的那几格里匀着挑；一格都没有的用离它最近的', () => {
  const frames = Array.from({ length: 12 }, (_, n) => ({ at: n + 0.5, src: `f${n}` }));
  expect(shotsFor({ from: 0, to: 6, w: 600 }, frames, 291)).toEqual(['f1', 'f4']);
  expect(shotsFor({ from: 20, to: 22, w: 60 }, frames, 291)).toEqual(['f11']);
  expect(shotsFor({ from: 0, to: 6, w: 600 }, [], 291)).toEqual([]);
});
