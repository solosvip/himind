import { expect, test } from 'vitest';
import type { Prompt } from '../../bridge';
import { minisOf } from './bundleCells';

test('小格子里有画面的在前，同一张画面只放一回，没画面的写题目，放不下的不要（防：一篇只配一张图，十格都是它）', () => {
  const some = [1, 2, 3, 4].map((id) => ({ id, title: `第 ${id} 条` }) as Prompt), pictures = new Map([[2, 'a'], [3, 'a'], [4, 'b']]);
  const told = (most: number) => minisOf(some, ({ id }) => pictures.get(id) ?? null, most).map((one) => one.src ?? one.title);
  expect(told(9)).toEqual(['a', 'b', '第 1 条', '第 3 条']);
  expect(told(3)).toEqual(['a', 'b', '第 1 条']);
});
