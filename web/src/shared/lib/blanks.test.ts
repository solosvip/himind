import { expect, it } from 'vitest';
import { blanks } from './blanks';

it('要换成自己的那几处：三种方括号都标出来，别的字原样（防复制的人看不出哪里要改）', () => {
  const out = blanks('主角是【豆子名】，〔花色〕的猫，[herb name] in a pot, [1] 不算');
  expect(out.filter((one) => one.blank).map((one) => one.text)).toEqual(['【豆子名】', '〔花色〕', '[herb name]']);
  expect(out.map((one) => one.text).join('')).toBe('主角是【豆子名】，〔花色〕的猫，[herb name] in a pot, [1] 不算');
});
