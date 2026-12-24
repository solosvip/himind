import { expect, test } from 'vitest';
import { partsOf } from './words';

test('中文照逗号切成几段，段里切成词，标点跟着前一个词；拼回去一个字不少', () => {
  const line = '让几个 AI 编程助手轮流值夜班，早上来收代码';
  const parts = partsOf(line);
  expect(parts.map((part) => part.join(''))).toEqual(['让几个 AI 编程助手轮流值夜班，', '早上来收代码']);
  expect(parts.flat().join('')).toBe(line);
  expect(parts[0]!.length).toBeGreaterThan(3);
  expect(parts.flat().some((word) => /^[，。\s]/.test(word))).toBe(false);
});

test('切碎的字并回一个词（防：「手冲」折成两行）', () => {
  expect(partsOf('手冲壶的水温计')[0]!.some((word) => word.includes('手冲'))).toBe(true);
});

test('没有逗号的是一段；英文不切（逗号后面折会剩半行空着）', () => {
  expect(partsOf('把网页攒成一个能提问的本地知识库')).toHaveLength(1);
  expect(partsOf('Fast, disk-efficient package manager')).toEqual([['Fast, disk-efficient package manager']]);
  expect(partsOf('')).toEqual([['']]);
});
