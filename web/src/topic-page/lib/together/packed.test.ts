import { expect, test } from 'vitest';
import { packed } from './packed';

test('两三个字的几样排在一行，长的一行一个（防：「照着做」「长知识」各占一行，一回的选择拉得老长）', () => {
  expect(packed(['照着做', '长知识'])).toEqual(['照着做、长知识']);
  expect(packed(['照着做', '编的画师：纸船怎么折'])).toEqual(['照着做', '编的画师：纸船怎么折']);
  expect(packed([])).toEqual([]);
});
