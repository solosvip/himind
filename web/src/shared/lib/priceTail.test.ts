import { expect, test } from 'vitest';
import { priceTail } from './priceTail';

test('按钮后面写大约多少钱；没填的不写，不要钱的照写（防：不知道多少钱写成 0 元）', () => {
  expect(priceTail(0.24)).toBe(' · 约 0.24 元');
  expect(priceTail(0)).toBe(' · 约 0 元');
  expect(priceTail(undefined)).toBe('');
  expect(priceTail(null)).toBe('');
});
