import { expect, test } from 'vitest';
import { countText } from './countText';

test('一万以上写几万（十万以上不带小数），一千以上加逗号', () => {
  expect(countText(0)).toBe('0');
  expect(countText(860)).toBe('860');
  expect(countText(5400)).toBe('5,400');
  expect(countText(12_000)).toBe('1.2万');
  expect(countText(20_000)).toBe('2万');
  expect(countText(410_000)).toBe('41万');
  expect(countText(1_234_567)).toBe('123万');
  expect([9999, 10_000, 12_345, 120_000].map((n) => countText(n, ' '))).toEqual(['9,999', '1 万', '1.2 万', '12 万']);
});
