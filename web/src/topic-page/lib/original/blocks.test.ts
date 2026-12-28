// 挨着的几行怎么成块，理由排在哪一块后面（第 13 张知识库工单）。
import { expect, test } from 'vitest';
import { blocksOf, lastRows, reasonsAfter } from './blocks';
import { rowsOf } from './rows';

const cut = (...texts: string[]) => {
  const rows = rowsOf(texts, []);
  return { rows, blocks: blocksOf(rows, { from: 0, to: rows.length }) };
};
const chunks = ({ blocks }: ReturnType<typeof cut>) => blocks.map((one) => one.chunks.map(({ from, to }) => [from, to]));

test('一段是一块，里面一行一件；一张表、一段代码、一排图各是一整件', () => {
  const four = cut('第一行\n第二行', '| 型号 | 多大 |\n| --- | --- |\n| 小号 | 240 |', '```\n水 240\n闷 30 秒\n```', '〔图 1〕\n〔图 2〕');
  expect(chunks(four)).toEqual([[[0, 1], [1, 2]], [[2, 4]], [[4, 6]], [[6, 8]]]);
});

test('引用和正文分开成两块；挨着的两张表各是各的（防：两张表并成一张，第二个表头混在中间）', () => {
  expect(cut('他说\n> 别冲滤纸\n我不同意').blocks.map((one) => one.quoted)).toEqual([false, true, false]);
  const table = '| 型号 | 多大 |\n| --- | --- |\n| 小号 | 240 |';
  expect(chunks(cut(`${table}\n${table}`))).toEqual([[[0, 2], [2, 4]]]);
});

test('只剩一栏时理由排在那一段底下；那一段后面还长的，紧跟着说完的那一行（防：看完一整篇文字稿才见到理由）', () => {
  const short = cut('甲\n乙\n丙', '丁'), long = cut(Array.from({ length: 20 }, (_, i) => `第${i}行`).join('\n'));
  expect(reasonsAfter(short.blocks, new Map([[0, 0], [1, 1], [2, 3]]))).toEqual(new Map([[2, [0, 1]], [3, [2]]]));
  expect(reasonsAfter(long.blocks, new Map([[0, 3], [1, 18]]))).toEqual(new Map([[3, [0]], [19, [1]]]));
});

test('每处批注在长叶子的那一行说完', () => {
  const none = { ends: [] }, end = (note: number) => ({ ends: [note] });
  expect(lastRows([[[none, end(1)]], [[none]], [[none], [end(0)]]])).toEqual(new Map([[1, 0], [0, 2]]));
});
