import { expect, test } from 'vitest';
import { cutsOf } from './filmCuts';

const cut = (seconds: number, ...list: (readonly [number, number])[]) =>
  cutsOf(seconds, list.map(([start, end]) => ({ start, end, at: 0, length: 1, line: null })));
const edges = (...asked: Parameters<typeof cut>) => cut(...asked).map(({ from, to }) => [from, to]);

test('和后台截画面剪在同一处（后台 PromptFilmTests 的 spans 也是这几组数；防：这一截里摆着隔壁那截的画面）', () => {
  expect(edges(8, [0, 3], [3, 8])).toEqual([[0, 3], [3, 8]]);
  expect(edges(9.4, [0.2, 4], [5, 9])).toEqual([[0, 5], [5, 9.4]]);
  expect(edges(12, [1, 4], [4, 8])).toEqual([[0, 1], [1, 4], [4, 8], [8, 12]]);
  expect(edges(5, [0, 3], [3, 8], [8, 12])).toEqual([[0, 3], [3, 5]]);
  expect(edges(3.1, [0, 3], [3, 8])).toEqual([[0, 3.1]]);
});

test('每一截记着写它的是第几段字；头上、尾上没写到的和整条没分段的不挂字', () => {
  expect(cut(12, [1, 4], [4, 8]).map((one) => one.beat)).toEqual([null, 0, 1, null]);
  expect(cut(15)).toEqual([{ from: 0, to: 15, beat: null }]);
});
