import { expect, test } from 'vitest';
import { filledText, slotName, slotNames } from './fill';

const text = 'A [CITY] street, [COLOR] rain on the [CITY] sign';
const slots = [...text.matchAll(/\[\w+\]/g)].map((one) => ({ at: one.index, length: one[0].length }));

test('换过的地方照换上的字复制，别的一个字不差；同名的一起换', () => {
  expect(filledText({ text, slots }, { '[CITY]': '旧港' })).toBe('A 旧港 street, [COLOR] rain on the 旧港 sign');
  expect(filledText({ text, slots })).toBe(text);
  expect(filledText({ text, slots: [...slots].reverse() }, { '[COLOR]': 'red' })).toBe('A [CITY] street, red rain on the [CITY] sign');
});

test('叠在一起的两处只换前一处（防：后面的字丢了一截）', () => {
  const twice = [{ at: 2, length: 6 }, { at: 3, length: 4 }];
  expect(filledText({ text, slots: twice }, { '[CITY]': 'X', CITY: 'Y' })).toBe(text.replace('[CITY]', 'X'));
});

test('要填几处：同名的算一处；念的时候不念括号', () => {
  expect(slotNames({ text, slots })).toEqual(['[CITY]', '[COLOR]']);
  expect([slotName('[CITY]'), slotName('【主角】'), slotName('{ 颜色 }')]).toEqual(['CITY', '主角', '颜色']);
});
