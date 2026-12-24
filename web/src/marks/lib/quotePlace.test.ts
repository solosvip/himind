// 一句原话在页上哪里（第 04 张知识库工单）：texts 是页上一段一段的字
import { expect, test } from 'vitest';
import { placeOf } from './quotePlace';

/** 标出来的字，一处一段 */
const marked = (texts: readonly string[], lines: readonly string[]) => placeOf(texts, lines).map(({ run, from, to }) => texts[run]!.slice(from, to));

test('整句标成一处，空白、换行不一样也认得（防：排版多一个空格就标不出来）', () => {
  expect(marked(['先说一句。酸就先磨 细一格，别的先别动。再说一句。'], ['酸就先磨细一格，别的先别动。'])).toEqual(['酸就先磨 细一格，别的先别动。']);
  expect(marked(['看 example.org/a 里的表，照着冲'], ['看 https://example.org/a 里的表'])).toEqual(['看 example.org/a 里的表']);
});

test('跨几段的，一段一处；中间夹着译文也找得到（防：对照着译文看时只标出头一行）', () => {
  expect(marked(['先把豆子称好', 'Weigh the beans first', '再把水烧到九十二度'], ['先把豆子称好', '再把水烧到九十二度'])).toEqual(['先把豆子称好', '再把水烧到九十二度']);
});

test('短的一行只标它自己那一处（防：前面别的「步骤：」也标黄，还滚到那里去）', () => {
  const texts = ['步骤：先看说明书', '别的话', '步骤：', '称十五克豆子，磨到第十四格'];
  expect(placeOf(texts, ['步骤：', '称十五克豆子，磨到第十四格']).map((spot) => spot.run)).toEqual([2, 3]);
});

test('同一句出现两回：标前后也对得上的那一回（防：标到开头的摘要里）', () => {
  const texts = ['一次只拧一格。摘要', '先别急着换豆子。一次只拧一格。冲一杯尝一杯。'];
  expect(placeOf(texts, ['先别急着换豆子。一次只拧一格。冲一杯尝一杯。']).map((spot) => spot.run)).toEqual([1]);
});

test('有一小句对不上，别的照标；一大半对不上当没有（防：全文还没到就标在不相干的地方、滚过去）', () => {
  expect(marked(['水温九十二度往上，低了就是一股酸味，烧开放半分钟'], ['水温九十二度往上，低了就是一股生酸，烧开放半分钟'])).toEqual(['水温九十二度往上，', '烧开放半分钟']);
  expect(placeOf(['步骤：看图'], ['步骤：', '称十五克豆子，磨到第十四格'])).toEqual([]);
  expect(placeOf(['一段字'], [])).toEqual([]);
});

test('表情这种一个字占两格的不切成两半（防：标黄的边上冒出一个乱码）', () => {
  expect(marked(['好喝☕️😀再来一杯'], ['好喝☕😀'])).toEqual(['好喝☕️😀']);
});
