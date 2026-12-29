import { expect, test } from 'vitest';
import type { Prompt } from '../../bridge';
import { stepsOf, tucked } from './steps';

const prompt = (id: number, steps: number[] = []) => ({ id, steps }) as unknown as Prompt;
const ids = (some: readonly Prompt[]) => some.map((one) => one.id);

test('前几步照先后收在成品里，自己不露；一张参考图给两段视频用的，两段里都有它', () => {
  const some = [prompt(9, [3, 1]), prompt(8, [3]), prompt(1), prompt(3), prompt(4)];
  expect([ids(stepsOf(some, 9)), ids(stepsOf(some, 8)), ids(stepsOf(some, 4))]).toEqual([[3, 1], [3], []]);
  expect(ids(some.filter((one) => !tucked(some, one)))).toEqual([9, 8, 4]);
});

test('成品移走了，前几步回到原处；前几步里少了一条的，剩下的照旧收着（防：删了成品，那几张图哪儿都找不到）', () => {
  const left = [prompt(1), prompt(3)], short = [prompt(9, [3, 1]), prompt(3)];
  expect(left.some((one) => tucked(left, one))).toBe(false);
  expect(ids(stepsOf(short, 9))).toEqual([3]);
});
