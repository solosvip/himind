// 原话去掉页上看不见的记号，拆成几行（第 04 张知识库工单）
import { expect, test } from 'vitest';
import { quoteLines } from './quoteLines';

test('一行一行的，行首的标题、列表、引用、步骤记号去掉（防：带着记号去找，页上一处都标不出来）', () => {
  expect(quoteLines('## 先磨细\n\n- 一次只拧一格\n> 冲一杯尝一杯\n1. 水温提到九十二度\n- [x] 豆子称好')).toEqual([
    '先磨细', '一次只拧一格', '冲一杯尝一杯', '水温提到九十二度', '豆子称好',
  ]);
});

test('图、行末的网址、代码块的围栏、表格的竖线不算原话（防：夹着一张图就标不出来）', () => {
  expect(quoteLines('先看刻度〔图 1〕再动手 〔链接：说明书 https://example.org/a〕')).toEqual(['先看刻度', '再动手']);
  expect(quoteLines('```bash\nbrew list\n```')).toEqual(['brew list']);
  expect(quoteLines('| 豆子 | 水 |\n| --- | --- |')).toEqual(['豆子', '水']);
});

test('句子里的小数、减号照旧（防：把「3.5 克」切成「5 克」）', () => {
  expect(quoteLines('3.5 克粉配 60 克水')).toEqual(['3.5 克粉配 60 克水']);
  expect(quoteLines('-5 度也能放')).toEqual(['-5 度也能放']);
});
