import { expect, test } from 'vitest';
import { isCode, piecesOf } from './textPieces';

const text = '**主体**：[CITY] 的雨夜，2 * 3 盏灯，*低角度*，[CITY] 的招牌';
const slots = [...text.matchAll(/\[CITY\]/g)].map((one) => ({ at: one.index, length: one[0].length }));
const said = (some: ReturnType<typeof piecesOf>) => some.filter((one) => one.kind !== 'plain').map((one) => `${one.kind}:${one.text}`);

test('只切不改：几截接起来就是原文（防：画出来的字和复制的对不上）', () => {
  for (const terms of [[], ['雨夜'], ['city', '灯']]) {
    expect(piecesOf({ text, slots }, { terms }).map((one) => one.text).join('')).toBe(text);
  }
  expect(piecesOf({ text, slots }, { from: 6, to: 20 }).map((one) => one.text).join('')).toBe(text.slice(6, 20));
});

test('可替换的地方、搜到的词、加粗的星号各是各的；乘号不算星号', () => {
  expect(said(piecesOf({ text, slots }, { terms: ['雨夜'] }))).toEqual(['dim:**', 'dim:**', 'slot:[CITY]', 'mark:雨夜', 'dim:*', 'dim:*', 'slot:[CITY]']);
});

test('搜的词在可替换的地方里：不切开，记着它有；两处叠着的只算前一处', () => {
  const [slot] = piecesOf({ text, slots }, { terms: ['city'] }).filter((one) => one.kind === 'slot');
  expect(slot).toMatchObject({ text: '[CITY]', hit: true });
  const twice = [{ at: 0, length: 6 }, { at: 2, length: 8 }];
  expect(piecesOf({ text: '一二三四五六七八九十', slots: twice }).map((one) => one.text)).toEqual(['一二三四五六', '七八九十']);
});

test('代码、JSON 那种用等宽字；平常的方括号开头不算', () => {
  expect([isCode('{\n  "scene": "rain"\n}'), isCode('[CITY] at night: a street'), isCode('一句话')]).toEqual([true, false, false]);
});
