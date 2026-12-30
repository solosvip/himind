// 开头那几条判断怎么读（第 32 张知识库工单）：结论一行一种情况，常见误解一行一句流传的话。写坏了的照普通的块画，字一个不丢。
import { describe, expect, it } from 'vitest';
import { cited, isBrief, readBlocks } from '../blocks';
import { asChoices, asMyths } from './read';

const text = (cell: readonly { text: string }[]) => cell.map((one) => one.text).join('');
const choices = (said: string) => readBlocks(said).map(asChoices);
const myths = (said: string) => readBlocks(said, 'myths').map(asMyths);

describe('结论', () => {
  const table = '| 情况 | 选择 | 代价 |\n| --- | --- | --- |\n| 两个人喝，常换豆子 | 中号[^s1][^s2] | 一个人用偏大 |\n| 一个人喝 | 小号 | |';

  it('三栏各归各位，几种情况一种一行，出处归那一条（防：三栏串了位，或者逗号印出来）', () => {
    const [block] = choices(table);
    expect(block?.kind).toBe('choices');
    if (block?.kind !== 'choices') return;
    expect(block.rows.map((row) => [row.when.map(text), text(row.pick), text(row.cost), row.claims])).toEqual([
      [['两个人喝', '常换豆子'], '中号', '一个人用偏大', ['s1', 's2']],
      [['一个人喝'], '小号', '', []],
    ]);
    expect(cited(block)).toEqual(['s1', 's2']);
  });

  it('栏数不对的还是一张表；前面多写了一句话的，那句话还在（防：写坏了一处，整节从页上没了）', () => {
    expect(choices('| 情况 | 选择 |\n| --- | --- |\n| 一个人喝 | 小号 |').map((one) => one.kind)).toEqual(['table']);
    expect(choices(`先看几个人喝。\n\n${table}`).map((one) => one.kind)).toEqual(['p', 'choices']);
  });
});

describe('常见误解', () => {
  it('左边是一整句话，能挂有误的那一句；右边照正文的句子读', () => {
    const [block] = myths('- **滤纸不用先冲水**[^s3]：不冲喝得出纸味[^s4]\n- **水越烫越香**：浅烘用 92 度就够[^s5]');
    expect(block?.kind).toBe('myths');
    if (block?.kind !== 'myths') return;
    expect(block.rows.map((row) => [row.name, row.wrong, row.line.flatMap((run) => run.claims ?? [])])).toEqual([
      ['滤纸不用先冲水', ['s3'], ['s4']],
      ['水越烫越香', [], ['s5']],
    ]);
    expect(cited(block)).toEqual(['s3', 's4', 's5']);
  });

  it('只有一条也照这样排；流传的话太长、排不进左边的，照普通清单画', () => {
    expect(myths('- **水越烫越香**：92 度就够[^s5]').map((one) => one.kind)).toEqual(['myths']);
    expect(myths('- **这一句流传的话写得实在太长了左边那一栏怎么摆都摆不下来的**：不对[^s5]').map((one) => one.kind)).toEqual(['list']);
  });
});

describe('正文一行一件事', () => {
  it('写了结论的一页，只有一条也排成两栏；别的页照旧要两条以上（防：老的页一条清单忽然换了样子）', () => {
    const one = '- **滤纸**：小号配 01 号[^s1]';
    expect(readBlocks(one, 'rows').map((block) => block.kind)).toEqual(['pairs']);
    expect(readBlocks(one).map((block) => block.kind)).toEqual(['list']);
  });

  it('名字后面挂着记号的不当两栏：记号会丢（防：有一处出处从页上没了）', () => {
    const [block] = readBlocks('- **滤纸**[^s1]：小号配 01 号\n- **杯底**：平的更匀[^s2]', 'rows');
    expect(block?.kind).toBe('list');
    expect(cited(block!)).toEqual(['s1', 's2']);
  });

  it('只有加黑的一句、没挂出处的，讲的是下面整段', () => {
    const brief = (said: string) => isBrief(readBlocks(said)[0]);
    expect([brief('**先磨细，再提水温**'), brief('**先磨细。** 水走得慢一点。'), brief('**先磨细**[^s1]'), brief('先磨细')]).toEqual([true, false, false, false]);
  });
});
