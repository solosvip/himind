import { expect, test } from 'vitest';
import { blocksOf, clockIn, isCode, piecesOf } from './textPieces';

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

test('画图参数连它的值单独一截，不许从中间折行（防：行尾剩一个「--」，下一行才是 ar 16:9）；搜着它时照样标黄；别的横线不管', () => {
  const words = (one: string, terms: string[] = []) => said(piecesOf({ text: one, slots: [] }, { terms }));
  expect(words('雨夜，浅景深 --ar 16:9 --style raw --v 7.0')).toEqual(['tight:--ar 16:9', 'tight:--style raw', 'tight:--v 7.0']);
  expect(words('--no text, watermark --raw --ar 3:4')).toEqual(['tight:--no text', 'tight:--raw', 'tight:--ar 3:4']);
  expect(words('film grain --ar 16:9', ['16:9'])).toEqual(['mark:16:9']);
  expect(words('hand-painted，a--b，写完了——再看，git commit --allow-empty')).toEqual(['tight:--allow']);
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

test('一段开头的时间写在哪几个字上：各种写法都认，前面加粗的星号不算；没写时间的不认', () => {
  const clock = (words: string) => {
    const whole = `前面一句。\n${words}`, span = clockIn(whole, { start: 0, end: 1, at: 6, length: words.length, line: null });
    return span && whole.slice(...span);
  };
  expect(['0–3s：贴着水面', '**SHOT 1 (0–5 seconds)** wide', '第1镜 0:03–0:08，雨停了', '从 3 秒到 6 秒，灯灭', '灯一盏盏灭了'].map(clock))
    .toEqual(['0–3s', 'SHOT 1 (0–5 seconds)', '第1镜 0:03–0:08', '从 3 秒到 6 秒', null]);
});

test('时间单独切出来，接起来还是原文', () => {
  const words = '**0–3s**：[CITY] 的雨夜', pieces = piecesOf({ text: words, slots: [{ at: 9, length: 6 }] }, { clock: [2, 6] });
  expect(pieces.map((one) => one.text).join('')).toBe(words);
  expect(said(pieces)).toEqual(['dim:**', 'clock:0–3s', 'dim:**', 'slot:[CITY]']);
});

test('照时间段切成几块，从头接到尾（防：放到哪一段，亮的是隔壁那段；段和段中间的字丢了）', () => {
  const words = '开头。\n0–3s：一。\n3–6s：二。\n\n最后。';
  const beat = (start: number, part: string) => ({ start, end: start + 3, at: words.indexOf(part), length: part.length, line: null });
  const blocks = blocksOf({ text: words, segments: [beat(0, '0–3s：一。'), beat(3, '3–6s：二。')] });
  expect(blocks.map(({ from, to, beat: at }) => [words.slice(from, to), at]))
    .toEqual([['开头。\n', null], ['0–3s：一。', 0], ['\n', null], ['3–6s：二。', 1], ['\n\n最后。', null]]);
});
