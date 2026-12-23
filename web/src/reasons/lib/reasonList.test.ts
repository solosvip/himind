import { expect, test } from 'vitest';
import { shifted, shownReasons, withReason } from './reasonList';

const table = [
  { id: 3, name: '写作参考', items: 0 },
  { id: 1, name: '好工具', items: 2 },
  { id: 2, name: '好看', items: 0 },
];

test('一条记着的照原因表的顺序写，表里没有了的不写（防：照记上的先后乱跳）', () => {
  expect(shownReasons({ reasons: [2, 9, 3] }, table).map((one) => one.name)).toEqual(['写作参考', '好看']);
  expect(shownReasons({}, table)).toEqual([]);
});

test('记上、去掉一个以后还是照原因表的顺序', () => {
  expect(withReason({ reasons: [2] }, 3, true, table)).toEqual([3, 2]);
  expect(withReason({ reasons: [3, 2] }, 3, false, table)).toEqual([2]);
  expect(withReason({}, 1, true, table)).toEqual([1]);
});

test('往前、往后挪一格，到头了不动', () => {
  expect(shifted(table, 1, -1).map((one) => one.id)).toEqual([1, 3, 2]);
  expect(shifted(table, 1, 1).map((one) => one.id)).toEqual([3, 2, 1]);
  expect(shifted(table, 3, -1).map((one) => one.id)).toEqual([3, 1, 2]);
});
