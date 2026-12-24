import { expect, it } from 'vitest';
import { localOriginal, photoSrc } from './localPhoto';

const SMALL = 'himind://files/thumb/42/1.webp?v=local-9000';

it('格子小用小图，大了换大一档；版本号照带', () => {
  expect(photoSrc(SMALL, 640, 4000)).toBe(SMALL);
  expect(photoSrc(SMALL, 736, 4000)).toBe(SMALL);
  expect(photoSrc(SMALL, 900, 4000)).toBe('himind://files/thumb/42/2.webp?v=local-9000');
});

it('不是拖进来的图、还没有图：原样', () => {
  const web = 'himind://files/thumb/42/1.webp?v=3f2a';
  expect(photoSrc(web, 2000, 4000)).toBe(web);
  expect(photoSrc(null, 2000, 4000)).toBeNull();
  expect(localOriginal(web)).toBe(web);
  expect(localOriginal(null)).toBeNull();
});

it('原图本来就不大：格子再大也用小图，不去要一份一样的', () => {
  expect(photoSrc(SMALL, 2000, 600)).toBe(SMALL);
});

it('原文件照小图的编号找', () => {
  expect(localOriginal(SMALL)).toBe('himind://files/local/42/original');
});
