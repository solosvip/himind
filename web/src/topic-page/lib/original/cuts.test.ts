// 一行字照查过的几句切成一截一截（第 13 张知识库工单）。
import { expect, test } from 'vitest';
import { cutRows, type Cut } from './cuts';
import { rowsOf } from './rows';

/** 在这几段里找到这几句，切开 */
function cut(blocks: readonly string[], ...said: readonly string[]): Cut[][][] {
  const notes = said.map((quote) => {
    const block = blocks.findIndex((one) => one.includes(quote)), from = blocks[block]!.indexOf(quote);
    return { at: [{ block, from, to: from + quote.length }] };
  });
  return cutRows(rowsOf(blocks, notes.flatMap((one) => one.at)), notes);
}
const words = (one: Cut) => one.text + one.tail + one.stop;
/** 每一截：字、归哪几句、哪几句到这里说完 */
const brief = (cuts: readonly Cut[]) => cuts.filter(words).map((one) => [words(one), one.notes.join(), one.ends.join()]);

test('两句挨着：各画各的，说完了各长各的叶子，标点跟着前一句（防：标点落到下一行开头）', () => {
  const cell = cut(['先磨细一格，再提水温。别的不动'], '先磨细一格', '再提水温')[0]![0]!;
  expect(brief(cell)).toEqual([['先磨细一格，', '0', '0'], ['再提水温。', '1', '1'], ['别的不动', '', '']]);
  expect(cell[0]!.stop).toBe('，');
});

test('叶子跟着最后一个词：那个词单拿出来，和叶子绑在一起不折行（防：叶子单独掉到下一行）', () => {
  const [one] = cut(['发酸先磨细豆子，别的先别动'], '发酸先磨细豆子')[0]![0]!;
  expect(one).toMatchObject({ text: '发酸先磨细', tail: '豆子', stop: '，' });
});

test('一句套在另一句里：里面那句照自己的画，外面那句两头接着，一个字不多不少', () => {
  const text = '一次只拧一格，冲一杯尝一杯，别两样一起改', cell = cut([text], text, '冲一杯尝一杯')[0]![0]!;
  expect(cell.map((one) => one.notes)).toEqual([[0], [1, 0], [0]]);
  expect(cell.map((one) => one.ends)).toEqual([[], [1], [0]]);
  expect(cell.map(words).join('')).toBe(text);
});

test('同一句写在好几行里：每行都画，只在最后一行长一片叶子（防：一句长出好几片）', () => {
  const rows = cut(['- 用了多少\n- 怎么冲的\n- 喝着怎么样'], '用了多少\n- 怎么冲的\n- 喝着怎么样');
  expect(rows.map(([cell]) => cell!.map((one) => [one.notes.length, one.ends.length]))).toEqual([[[1, 0]], [[1, 0]], [[1, 1]]]);
});

test('表里跨着几格的一句：每格都画，叶子长在最后一格', () => {
  const row = cut(['| 型号 | 考试 | 难题 |\n| --- | --- | --- |\n| 中号 | 77.72% | 88.42% |'], '中号 | 77.72% | 88.42%')[1]!;
  expect(row.map((cell) => cell.map((one) => [one.notes.length, one.ends.length]))).toEqual([[[1, 0]], [[1, 0]], [[1, 1]]]);
});

test('正好停在网址末尾的：网址不拆开（防：拆成两截就点不开了）', () => {
  const [one] = cut(['看 https://example.org/chart 就行'], '看 https://example.org/chart')[0]![0]!;
  expect(one).toMatchObject({ text: '看 https://example.org/chart', tail: '', ends: [0] });
});

test('没查过的字原样留着，合起来还是那一行', () => {
  const text = '开头一句。先磨细一格，再说别的，最后一句', cell = cut([text], '先磨细一格')[0]![0]!;
  expect(cell.map(words).join('')).toBe(text);
  expect(cell.filter((one) => one.notes.length)).toHaveLength(1);
});
