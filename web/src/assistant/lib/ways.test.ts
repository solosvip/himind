import { describe, expect, test } from 'vitest';
import type { FoundTopic, Item } from '../../bridge';
import { BLANK } from '../../search';
import { hintsFor } from './hints';
import type { Found } from './useFound';
import { doesText, justAsks, waysOf, type WaysInput } from './ways';

const found = (over: Partial<Found> = {}): Found => ({ items: [], total: 0, topics: [], claims: [], entries: [], prompts: [], failed: false, ...over });
const some = found({ items: [{ id: 1 } as Item], total: 1 }), inX = { ...BLANK, source: 'x' };
const words: WaysInput = { query: BLANK, q: '水温', picking: false, on: null, found: some, semantic: false, talking: false, noted: false };
const ways = (over: Partial<WaysInput>) => { const { enter, other } = waysOf({ ...words, ...over }); return [enter, other]; };

describe('回车做什么、⌘↩ 做什么', () => {
  test('几个词去搜，一句话交给助手，⌘↩ 都是另一种', () => {
    expect(ways({})).toEqual(['list', 'ask']);
    expect(ways({ q: '手冲的水温到底多少合适', found: null })).toEqual(['ask', 'list']);
    expect(ways({ found: found({ topics: [{ id: 'n1' } as FoundTopic] }) })).toEqual(['library', 'ask']);
  });

  test('几个词哪儿都没有：交给助手；会照意思找的还留着搜索。没问成、还没问回来的不算没有（防：断网时把词都发给助手）', () => {
    expect(ways({ found: found() })).toEqual(['ask', null]);
    expect(ways({ found: found(), semantic: true })).toEqual(['ask', 'list']);
    expect(ways({ found: found({ failed: true }) })).toEqual(['list', 'ask']);
    expect(ways({ found: null })).toEqual(['list', 'ask']);
  });

  test('放了条件的是在指定的地方搜：打一句话也先搜（防：在 X 里搜一句原话，被拿去问助手）', () => {
    expect(ways({ query: inX, q: '手冲的水温到底多少合适' })).toEqual(['list', 'ask']);
    expect(ways({ query: inX, found: found() })).toEqual(['list', 'ask']);
  });

  test('展开着、拿着选中的字：打什么都是跟助手说；什么都没打的不动', () => {
    expect(ways({ talking: true })).toEqual(['ask', 'list']);
    expect(ways({ talking: true, q: '' })).toEqual(['none', null]);
    expect(ways({ q: '' })).toEqual(['none', null]);
  });

  test('带着写好的标注：不用写字就能交给助手，写了的也不拿去搜（防：标注了三处，回车却去搜了那几个字）', () => {
    expect([ways({ noted: true, talking: true, q: '' }), ways({ noted: true, talking: true })]).toEqual([['ask', null], ['ask', null]]);
  });

  test('停在一行上打开它，挑条件时是选中', () => {
    expect(ways({ on: 'row' })).toEqual(['open', 'ask']);
    expect(ways({ picking: true })).toEqual(['pick', null]);
  });

  test('一句话不去边打边搜，放着条件的照旧搜', () => {
    const q = '手冲的水温到底多少合适';
    const cases = [words, { ...words, q }, { ...words, q, query: inX }, { ...words, talking: true }];
    expect(cases.map((one) => justAsks(one))).toEqual([false, true, false, true]);
  });

  test('右边写的和做的一样；上一句没答完时写要等', () => {
    const input = { q: '水温', found: some, semantic: false };
    expect([doesText('ask', false, input), doesText('ask', true, input), doesText('list', true, input)]).toEqual(['交给助手', '等待上一句答完', '列出全部 1 条']);
  });
});

test('能说的几句照正看着的给：选中的字最先，再是几条、一条、主题、提示词；没开着什么的不列', () => {
  expect(hintsFor({ page: 'X', item: 7, quote: '漂出港口' })[0]).toBe('这段话是什么意思');
  expect(hintsFor({ picked: [7, 9] })[0]).toBe('这几条各讲了什么');
  expect(hintsFor({ item: 7 })[0]).toBe('这条讲了什么');
  expect(hintsFor({ topic: 'n1' })).toHaveLength(2);
  expect(hintsFor({ prompt: 3 })).toHaveLength(2);
  expect(hintsFor({ page: 'X' })).toEqual([]);
});
