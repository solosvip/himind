import { expect, test } from 'vitest';
import { readingMinutes } from './readingMinutes';

test('约几分钟读完：英文按词、中文按字，不到一分钟写 1', () => {
  expect(readingMinutes('word '.repeat(600))).toBe(3);
  expect(readingMinutes('字'.repeat(800))).toBe(2);
  expect(readingMinutes("It's short.")).toBe(1);
  expect(readingMinutes('')).toBe(1);
});
