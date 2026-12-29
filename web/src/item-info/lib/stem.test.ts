import { expect, test } from 'vitest';
import { stemOf } from './stem';

test('茎经过每一片叶子的柄，收在最后一片上；一句都没露出来的没有茎（防：收着的主题名底下挂着一截）', () => {
  const path = stemOf(11, [16, 40, 100]);
  expect(path.startsWith('M11 16')).toBe(true);
  expect(path.match(/11 40/)).not.toBeNull();
  expect(path.endsWith('11 100')).toBe(true);
  expect(stemOf(11, [16])).toBe('');
  expect(stemOf(11, [])).toBe('');
});
