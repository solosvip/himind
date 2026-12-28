import { describe, expect, it } from 'vitest';
import { readBlocks } from './blocks';
import type { Table } from './tables';

const table = (...rows: string[]) => readBlocks(rows.join('\n'))[0] as Table;

describe('主题页里的表', () => {
  const CUPS = table(
    '| 滤杯 | 一次最多（横条，满 60 克） | 滴完 | 适合谁 | 价钱 |',
    '| --- | --- | --- | --- | --- |',
    '| 小号[^s1] | 15 克 | 2 分半 | 一个人喝 | 60 元 |',
    '| **大号** | 30 克 | 3 分 | 两三个人，或者想一次冲好放着慢慢喝 | 90 元[^s2] |',
  );

  it('第一栏是名字，短的、写着数的是数，别的是一段话；数在最后一段话前面的靠左、后面的靠右', () => {
    expect(CUPS.columns.map((one) => [one.name, one.kind, one.end, one.quiet])).toEqual([
      ['滤杯', 'name', false, false],
      ['一次最多', 'number', false, false],
      ['滴完', 'number', false, true],
      ['适合谁', 'text', false, true],
      ['价钱', 'number', true, false],
    ]);
    expect(CUPS.rank).toBeNull();
  });

  it('横条照写着的满是多少算几成；加黑的那一行标亮；哪一格引到的都算这一行的', () => {
    expect(CUPS.bar).toBe(1);
    expect(CUPS.rows.map((one) => [one.part, one.best, one.claims])).toEqual([[0.25, false, ['s1']], [0.5, true, ['s2']]]);
  });

  it('没写满是多少：这一栏最大的当满；没写单位的照这一栏用的单位（防：1.5 TB 画得比 800 GB 短）', () => {
    const sizes = table('| 盘 | 大小（横条） | 价钱 |', '| --- | --- | --- |', '| 甲 | 1.5 TB | 800 元 |', '| 乙 | 750 GB | 500 元 |', '| 丙 | 没写 | 300 元 |');
    expect(sizes.rows.map((one) => one.part)).toEqual([1, 0.5, null]);
    // 剩下那一栏是数：照普通的表排，不排成榜
    expect(sizes.rank).toBeNull();
  });

  it('只有名字、画横条的数、一句短话的排成榜；写在表头里的出处管整张表', () => {
    const ranks = table('| 谁[^s1] | 得分（横条，满 100） | |', '| --- | --- | --- |', '| **甲** | 92.1 | 最贵 |', '| 乙 | 81 | |');
    expect([ranks.rank, ranks.claims, ranks.columns.map((one) => one.kind)]).toEqual([2, ['s1'], ['name', 'number', 'text']]);
    expect(ranks.rows[0]!.part).toBeCloseTo(0.921);
    expect(table('| 谁 | 得分（横条） |', '| --- | --- |', '| 甲 | 92 |').rank).toBe(-1);
  });

  it('一段话都没有的，数全靠右', () => {
    const plain = table('| 谁 | 一月 | 二月 |', '| --- | --- | --- |', '| 甲 | 12 | 约 20 |');
    expect(plain.columns.map((one) => one.end)).toEqual([false, true, true]);
    expect(plain.bar).toBeNull();
  });
});
