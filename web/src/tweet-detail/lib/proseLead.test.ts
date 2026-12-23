import { describe, expect, it } from 'vitest';
import { leadLengths, leadOf } from './proseLead';
import { prose } from './proseLines';

/** 半粗的那几截，一行一截 */
const bold = (text: string, lead: string) => {
  const paras = prose(text);
  const lengths = leadLengths(paras, lead);
  return paras.flatMap((lines, p) => lines.map((line, n) => line.text.slice(0, lengths[p]![n]))).filter(Boolean);
};

describe('leadOf', () => {
  it('和列表露的同一句；一整段没有标点、长过两行的不加粗（防：一大块都是粗的）', () => {
    expect(leadOf('先说结论，这个好用。后面慢慢讲为什么')).toBe('先说结论，这个好用。后面慢慢讲为什么');
    expect(leadOf('没有标点的一大段'.repeat(12))).toBe('');
  });
});

describe('leadLengths', () => {
  it('整行就是那句：这一行半粗，下面的不动', () => {
    expect(bold('周末把书架重新理了一遍\n\n旧杂志全送人了', '周末把书架重新理了一遍')).toEqual(['周末把书架重新理了一遍']);
  });

  it('一行里只有前面一句是：到句号为止', () => {
    expect(bold('先说结论。后面慢慢讲。', '先说结论。')).toEqual(['先说结论。']);
  });

  it('列表里短行接在一起的：原文分几行，几行都半粗，补上去的逗号、空格不算（防：只粗了「兄弟们」）', () => {
    expect(bold('兄弟们\n这个工具真好用\n快去试', '兄弟们，这个工具真好用')).toEqual(['兄弟们', '这个工具真好用']);
    expect(bold('Wow\nThis is great', 'Wow This is great')).toEqual(['Wow', 'This is great']);
  });

  it('开头有记号、表情、网址的：从字开始对，网址在句子中间的一起半粗', () => {
    expect(bold('👇 下面是三个办法：\n1. 先装好', '下面是三个办法')).toEqual(['下面是三个办法']);
    expect(bold('https://example.com/a\n这个网站很好', '这个网站很好')).toEqual(['这个网站很好']);
    expect(bold('推荐 https://example.com/a 这个网站', '推荐 这个网站')).toEqual(['推荐 https://example.com/a 这个网站']);
  });

  it('一个表情占两个编码的也数得对（防：半粗停在字中间，切出乱码）', () => {
    expect(bold('这个🔥真的好用。后面', '这个🔥真的好用。')).toEqual(['这个🔥真的好用。']);
  });

  it('没有那句、对不上：都不加粗', () => {
    expect(bold('随便写写', '')).toEqual([]);
    expect(bold('随便写写', '另外一句')).toEqual([]);
  });
});
