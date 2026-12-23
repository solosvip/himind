// 中英文之间空一格：照新原型 检查/中英文空格.js 的六个例子
import { expect, test } from 'vitest';
import { pangu } from './pangu';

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
