import { createElement } from 'react';
import { renderToStaticMarkup } from 'react-dom/server';
import { expect, test } from 'vitest';
import { Words } from './Words';

test('一个词不从中间折，后面的空格留在外面（防：一句英文整个顶出去，不折行）；字一个不少', () => {
  const text = 'paper boats 停在窗台上', html = renderToStaticMarkup(createElement(Words, { text }));
  expect(html).toContain('>paper</span> <wbr/>');
  expect(html.replace(/<[^>]+>/g, '')).toBe(text);
});
