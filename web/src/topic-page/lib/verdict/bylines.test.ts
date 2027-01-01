// 一行一件事后面写谁说的、哪天（第 32 张知识库工单）：照原文发的日子，没写的写明是哪天存的；挨着几行同一个人的只写一回。
import { describe, expect, it } from 'vitest';
import type { Claim, Paragraph, SourceItem, Topic } from '../../../bridge';
import { planTopic } from '../plan';
import { bylinesOf, saidBy } from './bylines';

const NOW = new Date(2026, 11, 30, 12);
const day = (month: number, date: number) => new Date(2026, month - 1, date, 9).getTime();
const item = (key: string, author: string, publishedAt: number | null) =>
  ({ key, author, source: 'x', title: '编的一条', savedAt: day(12, 28), publishedAt }) as unknown as SourceItem;
const sources = new Map([item('a', '小林', day(12, 1)), item('b', '阿木', null), item('c', '小林', day(11, 5))].map((one) => [one.key, one]));
const claim = (id: string, supports: { item: string; who?: string; from?: string; removed?: boolean; relation?: string }[], more: Partial<Claim> = {}): Claim =>
  ({
    id, facet: 'f1', mark: 'single', unused: null, text: id,
    supports: supports.map((one) => ({ who: null, from: null, removed: null, relation: 'same', ...one })), ...more,
  }) as unknown as Claim;

describe('谁说的、哪天', () => {
  it('同一个人说过几回写最早那回；原文没写日子的写明是哪天存的（防：把存下的日子当成他说的日子）', () => {
    expect(saidBy([claim('s1', [{ item: 'a' }, { item: 'c' }, { item: 'b' }])], sources, NOW)).toEqual(['小林 · 11月5日', '阿木 · 存于 12月28日']);
  });

  it('没写作者的写标题，长的截短（防：几份文件都写「文件」，分不出是哪一份）', () => {
    const files = new Map(['搬家清单', '一份名字特别长怎么也写不完的搬家清单'].map((title, i) => [`f${i}`, { ...item(`f${i}`, '', null), source: 'file', title }]));
    const said = [claim('s1', [{ item: 'f0' }]), claim('s2', [{ item: 'f1' }])].map((one) => saidBy([one], files, NOW)[0]);
    expect(said).toEqual(['搬家清单 · 存于 12月28日', '一份名字特别长怎么也写不完的搬家… · 存于 12月28日']);
  });

  it('转述的写原来说的那个人；移出知识库的不算；同一天的几个人写在一起', () => {
    expect(saidBy([claim('s1', [{ item: 'a', who: '冲煮协会', from: 'relayed' }, { item: 'b', removed: true }])], sources, NOW)).toEqual(['冲煮协会 · 12月1日']);
    expect(saidBy([claim('s1', [{ item: 'a' }, { item: 'a', who: '冲煮协会', from: 'relayed' }])], sources, NOW)).toEqual(['小林、冲煮协会 · 12月1日']);
  });

  it('只写直接这么说的人；没有人直接说的，补充的也写（防：换成了 94 度，后面还写着说 92 度的那个人）', () => {
    expect(saidBy([claim('s1', [{ item: 'a' }, { item: 'b', relation: 'adds' }])], sources, NOW)).toEqual(['小林 · 12月1日']);
    expect(saidBy([claim('s1', [{ item: 'a' }, { item: 'b', relation: 'against' }])], sources, NOW)).toEqual(['小林 · 12月1日']);
    expect(saidBy([claim('s1', [{ item: 'c', relation: 'adds' }])], sources, NOW)).toEqual(['小林 · 11月5日']);
  });
});

describe('页上哪几处写', () => {
  const facets = [{ id: 'j1', name: '结论' }, { id: 'f1', name: '怎么选' }] as unknown as Topic['facets'];
  const paragraph = (id: string, facet: string, text: string): Paragraph => ({ id, facet, by: 'ai', text, stale: null }) as unknown as Paragraph;
  const claims = [claim('s1', [{ item: 'a' }]), claim('s2', [{ item: 'a' }]), claim('s3', [{ item: 'b' }]), claim('s4', [{ item: 'c' }])];
  const plan = planTopic({
    facets,
    claims,
    paragraphs: [
      paragraph('p1', 'j1', '| 情况 | 选择 | 代价 |\n| --- | --- | --- |\n| 一个人 | 小号[^s1] | 冲两回 |'),
      paragraph(
        'p2', 'f1',
        '**先看几个人喝**\n\n| 型号 | 多少 |\n| --- | --- |\n| 小号[^s1] | 240 |\n\n满格是一升。\n\n'
          + '- **纹路**：越深越快[^s2]\n- **杯底**：平的更匀[^s3]\n- **滤纸**：配 01 号[^s4]',
      ),
    ],
  });

  it('表的写在表下面那句说明后面；挨着的同一个人只写头一回；结论那几条不写（防：每行后面都是一样的名字，或者结论看着像他说的）', () => {
    // p2 的第 1 块是表、第 2 块是说明、第 3 块是清单；清单头一行和表是同一个人同一天
    expect([...bylinesOf(plan, sources, NOW)]).toEqual([['p2.2.0', ['小林 · 12月1日']], ['p2.3.1', ['阿木 · 存于 12月28日']], ['p2.3.2', ['小林 · 11月5日']]]);
  });

  it('以前写的一段段的页，只有一行一件事的几行写（防：每段话后面忽然都多出一个名字）', () => {
    const old = planTopic({
      facets: facets.slice(1), claims: [claim('s1', [{ item: 'a' }]), claim('s2', [{ item: 'c' }], { row: true })],
      paragraphs: [paragraph('p1', 'f1', '先看几个人喝[^s1]。')],
    });
    expect([old.judged, [...bylinesOf(old, sources, NOW)]]).toEqual([false, [['r-f1.0.0', ['小林 · 11月5日']]]]);
  });
});
