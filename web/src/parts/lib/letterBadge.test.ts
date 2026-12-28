import { expect, it } from 'vitest';
import { firstLetter } from './LetterBadge';

it('首字方块：跳过开头的引号和符号，字母大写（防格子里写个引号）', () => {
  expect([firstLetter('「手冲」记录'), firstLetter('brew timer'), firstLetter('《 》')]).toEqual(['手', 'B', '·']);
});
