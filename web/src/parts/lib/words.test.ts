import { createElement } from 'react';
import { renderToStaticMarkup } from 'react-dom/server';
import { expect, test } from 'vitest';
import { Words } from './Words';

test('一个词不从中间折，后面的空格留在外面（防：一句英文整个顶出去，不折行）；字一个不少', () => {
  const text = 'paper boats 停在窗台上', html = renderToStaticMarkup(createElement(Words, { text }));
  expect(html).toContain('>paper</span> <span');
  expect(html.replace(/<[^>]+>/g, '')).toBe(text);
});

test('两截中间不夹 <wbr>（防：Mac 自带的引擎把标题里的一个词画两遍；后台浏览器里看不出来）', () => {
  expect(renderToStaticMarkup(createElement(Words, { text: '先把豆子磨细，再降两度' }))).not.toContain('<wbr');
});
