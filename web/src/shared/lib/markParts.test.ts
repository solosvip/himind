// 搜索时标出命中的词：几个词都标、英文不分大小写、重叠的不标两回、没有词就是原样一段
import { expect, test } from 'vitest';
import { markParts } from './markParts';

const shown = (text: string, words: string[]) => markParts(text, words).map((part) => (part.hit ? `[${part.text}]` : part.text)).join('');

test('几个词都标，英文不分大小写，原文的大小写照旧', () => {
  expect(shown('讲讲提示词工程 Prompt，prompt 很重要', ['提示词', 'PROMPT'])).toBe('讲讲[提示词]工程 [Prompt]，[prompt] 很重要');
});

test('重叠的从先出现的、长的那个算，不标两回', () => {
  expect(shown('大模型和模型', ['模型', '大模型'])).toBe('[大模型]和[模型]');
  expect(shown('aaaa', ['aa'])).toBe('[aa][aa]');
});

test('没有词、空字、没命中：原样一段（防：空的 <mark> 或把整段吞了）', () => {
  expect(markParts('原文', [])).toEqual([{ text: '原文', hit: false }]);
  expect(markParts('原文', [''])).toEqual([{ text: '原文', hit: false }]);
  expect(markParts('', ['词'])).toEqual([]);
  expect(shown('原文', ['别的'])).toBe('原文');
});
