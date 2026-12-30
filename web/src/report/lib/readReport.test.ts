import { describe, expect, test } from 'vitest';
import type { Report, ReportFigure, ReportSource } from '../../bridge';
import { citedBits } from '../../shared';
import { glued, numbersOf, reportText, spotsOf, textsOf } from './readReport';

const figure = (text: string): ReportFigure =>
  ({ key: 'x/101', text, film: false, src: 'himind://files/item/7/1.webp', poster: null, width: 1200, height: 800 });
const source = (key: string, title: string): ReportSource => ({ key, group: 'item', kind: 'item', title, note: null, id: null, item: null, gone: false });
const report: Report = {
  id: 4, title: '纸船怎么折', asked: '', state: 'done', checking: false, problem: null, beganAt: new Date('2026-11-10T01:03:00Z'), edits: 0,
  blocks: [
    { kind: 'text', text: '两种折法[[x/101|纸船漂出港口]]，差在底。' },
    { kind: 'heading', text: '怎么折' },
    { kind: 'list', ordered: true, items: [{ text: '对折两回[[n0000000301]]', figures: [figure('折到一半')] }, { text: '把底撑开', figures: [] }] },
    { kind: 'table', head: ['', '薄纸', '厚纸'], rows: [['漂多久', '一刻钟', '没写到']] },
    { kind: 'figures', figures: [figure('画出来的样子')] },
  ],
  sources: [source('n0000000301', '纸船怎么折'), source('x/101', '纸船遇见纸鲸'), source('p5', '纸船出港')],
};
const bits = (text: string) => citedBits(text, numbersOf(report.sources));
const shown = (text: string) =>
  glued(bits(text)).map((one) => (one.kind === 'glue' ? one.bits : [one]).map((bit) => (bit.kind === 'cite' ? `[${bit.n}]` : bit.text)).join(''));

describe('一份报告里的出处', () => {
  test('从头到尾数哪几处指着哪一条，号照右边那一列（防：正文写 2，右边第二条是别的）', () => {
    expect(spotsOf(report).map((one) => [one.n, one.source.key, one.quote])).toEqual([[2, 'x/101', '纸船漂出港口'], [1, 'n0000000301', undefined]]);
  });

  test('一块里的字照从上到下的先后：一步的字、它的图底下的字、下一步；表格一行一行（防：第几处数错，亮的是另一颗）', () => {
    const [, , list, table, figures] = report.blocks;
    expect(textsOf(list!)).toEqual(['对折两回[[n0000000301]]', '折到一半', '把底撑开']);
    expect(textsOf(table!)).toEqual(['', '薄纸', '厚纸', '漂多久', '一刻钟', '没写到']);
    expect(textsOf(figures!)).toEqual(['画出来的样子']);
  });

  test('小数字和前面两个字、后面的标点连着，不单独落到下一行；前面是数、英文的整个词连着', () => {
    expect(shown('把底撑开[[x/101]]。再晾干')).toEqual(['把底', '撑开[2]。', '再晾干']);
    expect(shown('最好 16G[[x/101]][[p5]]，慢慢来')).toEqual(['最好 ', '16G[2][3]，', '慢慢来']);
    expect(shown('[[x/101]]开头就是')).toEqual(['[2]', '开头就是']);
  });

  test('复制出来的：出处写成 [2]，表格里的竖线不拆格，最后列出是哪几条', () => {
    const piped = { kind: 'table' as const, head: ['', '一'], rows: [['甲 | 乙', '二']] };
    const text = reportText({ ...report, blocks: [...report.blocks, piped] }, new Date('2026-12-30T00:00:00Z'));
    expect(text).toContain('# 纸船怎么折\n\n');
    expect(text).toContain('两种折法[2]，差在底。\n\n## 怎么折\n\n1. 对折两回[1]\n2. 把底撑开');
    expect(text).toContain('| 甲 \\| 乙 | 二 |');
    expect(text.endsWith('## 来源\n\n1. 纸船怎么折\n2. 纸船遇见纸鲸\n3. 纸船出港')).toBe(true);
    expect(text, '防：记号、图的占位复制了出去').not.toMatch(/\[\[|himind:/);
  });
});
