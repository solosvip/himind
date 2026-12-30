import { describe, expect, test } from 'vitest';
import { bareText, citedBits, replaceCites } from './citedText';

const only = (key: string) => (key === 'x/1' ? 1 : key === 'n2' ? 2 : null);

describe('助手写的话里带着的记号', () => {
  test('拆成一截截的字和出处：加粗的单独一截，照抄的原话跟着出处，编号对不上的不露（防：正文里露出 [[x/9|…]]）', () => {
    expect(citedBits('**先看**内存[[x/1|内存最好 16G]]，再下载[[n2]]。[[x/9|没有这条]]', only)).toEqual([
      { kind: 'text', text: '先看', strong: true },
      { kind: 'text', text: '内存' },
      { kind: 'cite', n: 1, quote: '内存最好 16G' },
      { kind: 'text', text: '，再下载' },
      { kind: 'cite', n: 2, quote: undefined },
      { kind: 'text', text: '。' },
    ]);
  });

  test('原话里有竖线、单个方括号的照样认得完', () => {
    expect(citedBits('三栏[[x/1|痛点 | 替代 [备注] | 价格]]', only).at(-1)).toEqual({ kind: 'cite', n: 1, quote: '痛点 | 替代 [备注] | 价格' });
  });

  test('只留字；换掉每一个记号', () => {
    expect(bareText('**先看**内存[[x/1|内存最好 16G]]。')).toBe('先看内存。');
    expect(replaceCites('甲[[ x/1 |一]]乙[[n2]]', (_, key, quote) => `<${key}:${quote ?? ''}>`)).toBe('甲<x/1:一>乙<n2:>');
  });
});
