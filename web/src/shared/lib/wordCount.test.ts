import { expect, test } from 'vitest';
import { wordCount } from './wordCount';

test('汉字一个算一个，标点、空格、换行不算', () => {
  expect(wordCount('把一封长信改短，\n语气留着。')).toEqual({ han: 11, words: 0 });
  expect(wordCount('')).toEqual({ han: 0, words: 0 });
});

test('英文一个单词算一个：带撇号、连字符、小数点的不拆开', () => {
  expect(wordCount("Don't crop the high-res photo: 3.5mm, 2 lights.")).toEqual({ han: 0, words: 8 });
});

test('中英文混着写：挨着的汉字不把单词吞掉', () => {
  expect(wordCount('用Markdown写，不超过300字')).toEqual({ han: 6, words: 2 });
});

test('列表的横杠、加粗的星号、花括号这些符号不算', () => {
  expect(wordCount('- **one**\n- { "two": [] }')).toEqual({ han: 0, words: 2 });
});
