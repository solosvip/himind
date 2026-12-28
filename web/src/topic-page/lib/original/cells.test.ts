// 原文里的表：一格折不折行、几栏怎么分宽（第 13 张知识库工单）。
import { expect, test } from 'vitest';
import { foldOf, sharesOf } from './cells';
import { rowsOf } from './rows';

const cellOf = (text: string) => [{ from: 0, text }];

test('几个字的格不折行；长的折行，词和文件名不从中间断开；一长串没处断的才断开（防：文件名最后一个字母自己掉一行、一串网址把表撑得老宽）', () => {
  expect(foldOf(cellOf('两分钟到两分半'))).toBeUndefined();
  expect(foldOf(cellOf('两个人喝，或者想多试几种豆子的'))).toBe('words');
  expect(foldOf(cellOf('grinder/Coffee-Mill-{A1,B2_0}.json'))).toBe('words');
  expect(foldOf(cellOf('https://example.org/dripper/size/compare/all'))).toBe('any');
});

test('字多的那一栏宽一点，短的不会被挤没；少写了几格的那行不碍事', () => {
  const shares = sharesOf(rowsOf([`| 型号 | 说明 |\n| --- | --- |\n| 小号 | ${'说'.repeat(100)} |\n| 大号 |`], []));
  expect(shares).toHaveLength(2);
  expect(shares[0]).toBeCloseTo(Math.sqrt(2));
  expect(shares[1]).toBeCloseTo(10);
});
