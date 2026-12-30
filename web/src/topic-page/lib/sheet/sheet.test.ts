// 改一段时拆成一行一格、再拼回去。防：没动过的字存回去变了样；加黑、竖线、号露给人看；改过一格，页上排出来换了一种样子。
import { describe, expect, it, test } from 'vitest';
import sample from '../../../../../app/Tests/Samples/knowledge/page-forms.json';
import { readBlocks, type Shape } from '../blocks';
import { fromDraft, toDraft } from '../edits';
import { numbersOf, readSheet, writeSheet, type Row } from './sheet';

/** 一行写成「种类/几格：格｜格」 */
const seen = (rows: readonly Row[]) => rows.map((row) => `${row.look}/${row.form} ${row.cells.join(' ┃ ')}`);
/** 每一行都当改过，照新写法重写一遍 */
const rewritten = (text: string) => writeSheet(readSheet(text).map((row) => ({ ...row, raw: null })));

const EXTRA = [
  { name: '步骤中间夹着一段话，下面接着数', text: ['1. 先磨细一格[^s1]', '2. 再尝一杯', '', '还是酸的话：', '', '3. 水温加两度', '4) 换一种写法的号'] },
  { name: '全写成 1.', text: ['1. 磨豆', '1. 冲水', '1. 等三十秒'] },
  { name: '缩进的一项、引用、小标题、代码、空行多空了一行', text: [
    '## 怎么记', '- 先记水温', '  - 用温度计', '  接着上一项写的', '', '', '> 今天的豆子：', '>', '> 磨到几格：', '', '```text', '92 度', '', '| 不是表 |', '```[^s2]', '收尾一句',
  ] },
  { name: '表：少写一格、加黑的一格、字里有竖线、表头管整张表', text: [
    '| 型号[^s9] | 重量（横条，满 1 千克）[^s8] | 说明 |', '|:--|--:|---|', '| **小号**[^s1] | 120 克 |', '| 大号 | 300 克 | 一人\\|两人 |', '', '横条满格是一千克。',
  ] },
  { name: '加黑半句后面不空格、整段只有加黑的', text: ['**先调磨度**，再调水温。[^s1]', '', '**整段都是重点。**[^s2]'] },
];
const all: { name: string; text: string[]; shape?: Shape }[] = [
  ...sample.cases,
  ...EXTRA,
  ...sample.verdicts.map((one) => ({ ...one, shape: 'rows' as const })),
  ...sample.myths.map((one) => ({ ...one, shape: 'myths' as const })),
];

test.each(all.map((one) => [one.name, one] as const))('%s', (_name, one) => {
  const stored = one.text.join('\n').trim(), { text, refs } = toDraft(stored);
  expect(fromDraft(writeSheet(readSheet(text)), refs)).toBe(stored);
  const again = fromDraft(rewritten(text), refs);
  expect(readBlocks(again, one.shape)).toEqual(readBlocks(stored, one.shape));
});

describe('框里看到的', () => {
  it('加黑半句单独一格，名字和说明分开，步骤没有号，表一格一格；记号跟着自己那句', () => {
    const rows = readSheet([
      '**先磨细〔1〕。** 流得太快。', '', '- **纹路深**：水走得快〔2〕', '- **240 毫升**｜小号｜一次最多', '- 旧滤杯照样能用', '1. 倒水', '2. 等着', '',
      '| 型号 | 重量（横条，满 1 千克） |', '| --- | --- |', '| **小号**〔3〕 | 120 克 |',
    ].join('\n'));
    expect(seen(rows)).toEqual([
      'text/lead 先磨细〔1〕。 ┃ 流得太快。', 'list/pair 纹路深 ┃ 水走得快〔2〕', 'list/cells 240 毫升 ┃ 小号 ┃ 一次最多', 'list/plain 旧滤杯照样能用',
      'steps/plain 倒水', 'steps/plain 等着', 'head/row 型号 ┃ 重量', 'table/row 小号〔3〕 ┃ 120 克',
    ]);
    expect(numbersOf(rows)).toEqual([0, 0, 0, 0, 1, 2, 0, 0]);
  });
});

describe('改过的一行怎么写回去', () => {
  const change = (text: string, cells: string[]) => writeSheet(readSheet(text).map((row, i) => (i === 0 ? { ...row, raw: null, cells } : row)));
  it('记号放在加黑外面；半句没了只剩后面的话；名字后面多打的冒号不重复', () => {
    expect(change('**先磨细〔1〕。** 流得太快。', ['先磨粗〔1〕。', '流得太慢。'])).toBe('**先磨粗**〔1〕。 流得太慢。');
    expect(change('**先磨细。** 流得太快。', ['', '流得太慢。'])).toBe('流得太慢。');
    expect(change('- **纹路深**：水走得快', ['纹路浅：', '水走得慢'])).toBe('- **纹路浅**：水走得慢');
    expect(change('- **纹路深**：水走得快', ['', '水走得慢'])).toBe('- 水走得慢');
  });
  it('格里自己打的竖线不会多出一栏', () => {
    const [head, line] = ['| 型号 | 说明 |', '| --- | --- |'], rows = readSheet(`${head}\n${line}\n| 小号 | 一人 |`);
    const text = writeSheet(rows.map((row) => (row.look === 'table' ? { ...row, raw: null, cells: ['小号', '一人|两人'] } : row)));
    expect(readSheet(text).at(-1)!.cells).toEqual(['小号', '一人|两人']);
    expect(readBlocks(change('- **大**｜小', ['大', '左｜右']))).toMatchObject([{ kind: 'grid', cells: [{ says: [[{ text: '左／右' }]] }] }]);
  });
  it('空着的行不写；表里一行都没有了，表头也不写', () => {
    const empty = (row: Row): Row => ({ ...row, raw: null, cells: row.cells.map(() => ' ') });
    const blank = (text: string) => writeSheet(readSheet(text).map((row, i) => (i > 0 && row.look !== 'head' ? empty(row) : row)));
    expect(blank('先磨细。\n\n- 一条\n- 两条')).toBe('先磨细。');
    expect(blank('先磨细。\n\n| 型号 |\n| --- |\n| 小号 |')).toBe('先磨细。');
  });
});
