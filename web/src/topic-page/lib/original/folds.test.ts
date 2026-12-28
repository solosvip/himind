// 很长的原文收起中间几截（第 13 张知识库工单）。
import { expect, test } from 'vitest';
import { foldRows } from './folds';
import { rowsOf } from './rows';

const line = (n: number) => `第${n}行`.padEnd(100, '说');
/** 从 0 起这么多行，一行一百字 */
const long = (many: number) => rowsOf(Array.from({ length: many }, (_, i) => line(i)), []);

test('不长的整篇摆出来，一截都不收', () => {
  expect(foldRows(long(16), new Set())).toEqual([{ from: 0, to: 16 }]);
  expect(foldRows([], new Set())).toEqual([]);
});

test('长的留开头三行、查过的话前后各两行，别的收起来，写明几个字（防：一上来就是几千字，找不到查过的那句）', () => {
  expect(foldRows(long(30), new Set([12]))).toEqual([
    { from: 0, to: 3 },
    { from: 3, to: 10, size: 700 },
    { from: 10, to: 15 },
    { from: 15, to: 30, size: 1500 },
  ]);
});

test('收起来还不到两百字的不收，和上面的接着摆（防：多点一下只露出一两行）', () => {
  expect(foldRows(long(20), new Set([6, 12]))).toEqual([{ from: 0, to: 15 }, { from: 15, to: 20, size: 500 }]);
});

test('一张长表只收中间几行：表头留着，上下还是同一张表（防：一张表断成两截，下半截没有表头、几栏对不齐）', () => {
  const table = ['| 型号 | 说明 |', '| --- | --- |', ...Array.from({ length: 12 }, (_, i) => `| 第${i}号 | ${line(i)} |`)].join('\n');
  const rows = rowsOf([line(0), line(1), line(2), line(3), line(4), line(5), table, line(6), line(7), line(8)], []);
  const [open, hidden, kept, tail] = foldRows(rows, new Set([16]));
  expect(open).toEqual({ from: 0, to: 3 });
  expect(hidden).toMatchObject({ from: 3, to: 6 });
  expect(kept).toMatchObject({ from: 6, to: 19, inner: [{ from: 7, to: 14 }] });
  expect(rows[6]).toMatchObject({ kind: 'cells', top: true });
  expect(tail).toMatchObject({ from: 19, to: 22 });
});

test('从正文一直收到表里的，照旧收成一截', () => {
  const table = ['| 型号 | 说明 |', '| --- | --- |', ...Array.from({ length: 8 }, (_, i) => `| 第${i}号 | ${line(i)} |`)].join('\n');
  const rows = rowsOf([...Array.from({ length: 12 }, (_, i) => line(i)), table], []);
  expect(foldRows(rows, new Set([1]))).toEqual([{ from: 0, to: 4 }, { from: 4, to: rows.length, size: expect.any(Number) }]);
});
