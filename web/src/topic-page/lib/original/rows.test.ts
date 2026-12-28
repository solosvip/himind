// 原文一段段的字分成页上的一行行（第 13 张知识库工单）。
import { expect, test } from 'vitest';
import { rowsOf, sizeOf, type Row } from './rows';

const brief = (rows: readonly Row[]) => rows.map((row) => [row.kind, row.level, row.cells.map((cell) => cell.map((one) => one.text).join('')).join('|')]);

test('标题、列表、引用、分隔线各认出来，行首的记号不画（防：满页的 # 和 - ）', () => {
  const rows = rowsOf(['# 手冲记录', '## 水温', '- 先磨细\n  - 一次一格\n> 夜里不睡：我也试过', '---', '平常的一句'], []);
  expect(brief(rows)).toEqual([
    ['head', 1, '手冲记录'], ['head', 2, '水温'], ['item', 0, '先磨细'], ['item', 1, '一次一格'], ['text', 0, '夜里不睡：我也试过'], ['rule', 0, ''], ['text', 0, '平常的一句'],
  ]);
  expect(rows.map((row) => row.quoted)).toEqual([false, false, false, false, true, false, false]);
});

test('每一截字记着自己是那一段里的第几个字：行首的记号、前面几行都算进去（防：线画歪了几个字）', () => {
  const text = '第一行\n- 先磨细一格，别的先别动', row = rowsOf([text], [])[1]!, [span] = row.cells[0]!;
  expect(text.slice(span!.from, span!.from + span!.text.length)).toBe('先磨细一格，别的先别动');
});

test('评论写了好几段的，后面几段接着算那一条的话，缩进着；不缩进了就断开（防：第二段掉出来，看着是另一个人说的）', () => {
  const rows = rowsOf(['- 早班车：那深烘的呢', '  我都是九十度冲', '说回正文', '  首行空两格的平常一段'], []);
  expect(brief(rows)).toEqual([['item', 0, '早班车：那深烘的呢'], ['text', 1, '我都是九十度冲'], ['text', 0, '说回正文'], ['text', 0, '首行空两格的平常一段']]);
});

test('表认出表头，一格一格切开；底下那行横杠不画；末尾没写竖线的也算一格', () => {
  const rows = rowsOf(['| 型号 | 一次最多 |\n| --- | :-: |\n| 小号 | 240 毫升 |\n| 大号 | 720'], []);
  expect(brief(rows)).toEqual([['cells', 0, '型号|一次最多'], ['cells', 0, '小号|240 毫升'], ['cells', 0, '大号|720']]);
  expect(rows.map((row) => row.top)).toEqual([true, false, false]);
});

test('代码照原样，一行一行，空行也留着；开了又在同一行关的也是代码', () => {
  const rows = rowsOf(['```sh\nbrew  --beans 15\n\n  --water 240\n```\n说完了', '``` 磨到第 14 格 ```'], []);
  expect(brief(rows)).toEqual([['code', 0, 'brew  --beans 15'], ['code', 0, ''], ['code', 0, '  --water 240'], ['text', 0, '说完了'], ['code', 0, '磨到第 14 格']]);
});

test('图和视频从字里拿出来单放，前后的字还在', () => {
  const [row] = rowsOf(['先看这张〔图 2〕再看〔视频 1〕'], []);
  expect(brief([row!])).toEqual([['text', 0, '先看这张再看']]);
  expect(row!.shots).toEqual([{ kind: 'image', n: 2 }, { kind: 'video', n: 1 }]);
});

test('后台附在行末的网址不画；查过的那句就在网址里的留着', () => {
  const text = '对照表在这里 〔链接：https://example.org/chart〕', at = text.indexOf('https');
  expect(brief(rowsOf([text], []))).toEqual([['text', 0, '对照表在这里']]);
  expect(brief(rowsOf([text], [{ block: 0, from: at, to: at + 10 }]))).toEqual([['text', 0, text]]);
});

test('数一行几个字：空白不算', () => {
  expect(rowsOf(['| 水温 92 度 | 半 分钟 |'], []).map(sizeOf)).toEqual([8]);
});
