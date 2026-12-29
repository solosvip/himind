// 中英文之间空一格：照新原型 检查/中英文空格.js 的六个例子
import { expect, test } from 'vitest';
import { pangu, spaced } from './pangu';

test.each([
  ['在Reddit里搜', '在 Reddit 里搜'],
  ['X的废纸篓', 'X 的废纸篓'],
  ['小红书的废纸篓', '小红书的废纸篓'],
  ['会用浏览器打开YouTube主页', '会用浏览器打开 YouTube 主页'],
  // 数字不空、已经空了的不多加
  ['10月17日', '10月17日'],
  ['AI 工具', 'AI 工具'],
])('「%s」写成「%s」', (text, want) => {
  expect(pangu(text)).toBe(want);
});

test('接在中文后面的一段：数字、英文打头的空一格，中文打头的不空（防：写成「已拆出9 句说法」「已拆出 说法」）', () => {
  expect(['9 句说法', 'Claude Code', '说法', '「甲」', ''].map((text) => `前面${spaced(text)}`)).toEqual(['前面 9 句说法', '前面 Claude Code', '前面说法', '前面「甲」', '前面']);
});
