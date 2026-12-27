import { expect, test } from 'vitest';
import { parseTranslationProgress, translatedPercent } from './translationProgress';

const half = { done: 350, total: 1000, pieces: 12, running: true };

test('翻到几成：读得懂照原样，缺一样、数不对的当没有', () => {
  expect(parseTranslationProgress(half)).toEqual(half);
  expect(parseTranslationProgress(undefined)).toBeNull();
  expect(parseTranslationProgress({ ...half, running: undefined })).toBeNull();
  expect(parseTranslationProgress({ ...half, total: 0 })).toBeNull();
  expect(parseTranslationProgress({ ...half, done: 1001 })).toBeNull();
});

test('写成百分之几：照字数；没翻完最多写 99；一两段的不写', () => {
  expect(translatedPercent(half)).toBe(35);
  expect(translatedPercent({ ...half, done: 0 })).toBe(0);
  expect(translatedPercent({ ...half, done: 999 })).toBe(99);
  // 防：最后一段刚翻好、还没存完就写 100%，看着像卡住了
  expect(translatedPercent({ ...half, done: 1000 })).toBe(99);
  expect(translatedPercent({ ...half, pieces: 2 })).toBeNull();
  expect(translatedPercent(null)).toBeNull();
});
