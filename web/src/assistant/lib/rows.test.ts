import { describe, expect, test } from 'vitest';
import type { FoundClaim, FoundEntry, FoundTopic, Item, Prompt } from '../../bridge';
import { KB } from '../../nav';
import { BLANK, type Conditions } from '../../search';
import { around, cycle, enterDoes, enterText, itemWords, nothing, rowsOf, stepTo } from './rows';
import type { Found } from './useFound';

const item = (id: number, lead = `第 ${id} 条`, over: Partial<Item> = {}) => ({ id, source: 'x', lead, ...over }) as Item;
const topic = (id: string, name: string) => ({ id, name, line: '', path: [] }) as unknown as FoundTopic;
const claim = (id: string, text: string) => ({ id, text, topic: { id: 'n1', name: '手冲' } }) as unknown as FoundClaim;
const entry = (id: string, title: string) => ({ id, title, summary: '' }) as unknown as FoundEntry;
const prompt = (id: number) => ({ id, title: `提示词 ${id}` }) as Prompt;
const found = (over: Partial<Found> = {}): Found => ({ items: [], total: 0, topics: [], claims: [], entries: [], prompts: [], failed: false, ...over });
const inKb: Conditions = { ...BLANK, source: KB };
const six = [1, 2, 3, 4, 5, 6].map((id) => item(id));

describe('列什么', () => {
  const keys = (one: Found, query = BLANK, words = ['水温']) => rowsOf(one, query, words).map((row) => row.key);

  test('题目就叫这个的主题排最前，别的主题、提示词在收藏后面，各最多一行，一共五行', () => {
    const more = { items: six, prompts: [prompt(7), prompt(8)] };
    expect(keys(found({ ...more, topics: [topic('n1', '粉水比'), topic('n2', '水温多少合适')] }))).toEqual(['topic-n2', 'item-1', 'item-2', 'item-3', 'prompt-7']);
    expect(keys(found({ ...more, topics: [topic('n1', '粉水比')] }))).toEqual(['item-1', 'item-2', 'item-3', 'topic-n1', 'prompt-7']);
    expect(keys(found({ items: six, entries: [entry('e1', '校对器')] }))).toEqual(['item-1', 'item-2', 'item-3', 'item-4', 'entry-e1']);
  });

  test('只在知识库里找的：主题、句子、条目（防：条目那几种方向的一条都不列，像是没有）', () => {
    const one = found({ items: six, topics: [topic('n1', '粉水比')], claims: [claim('c1', '水温低两度')], entries: [entry('e1', '温度计')] });
    expect(keys(one, inKb)).toEqual(['topic-n1', 'claim-c1', 'entry-e1']);
  });

  test('还没问回来、没打字：不列', () => {
    expect(rowsOf(null, BLANK, ['水温'])).toEqual([]);
    expect(keys(found({ items: six }), BLANK, [])).toEqual([]);
  });
});

describe('↑↓ 怎么走', () => {
  const up = ['a', 'b'], down = ['1', '2'];
  test('↓ 先到第一行，从第一行再往上是上面那一排，走出两头回到框里', () => {
    expect(stepTo(null, 1, up, down)).toBe('1');
    expect(stepTo('1', -1, up, down)).toBe('a');
    expect(stepTo('a', -1, up, down)).toBe('b');
    expect(stepTo('b', -1, up, down)).toBeNull();
    expect(stepTo('2', 1, up, down)).toBeNull();
    expect(stepTo(null, -1, up, down)).toBe('2');
  });
  test('没有行、什么都没有、停着的那一样没了', () => {
    expect(stepTo(null, 1, up, [])).toBe('a');
    expect(stepTo(null, 1, [], [])).toBeNull();
    // 防：打「sgy」按 ↓，挑中的是「向助手提问」，不是上面那颗「上个月」
    expect([stepTo(null, 1, up, [], ['问']), stepTo('a', 1, up, [], ['问'])]).toEqual(['a', '问']);
    expect([stepTo('2', 1, up, down, ['问']), stepTo(null, 1, [], [], ['问'])]).toEqual(['问', '问']);
    expect(stepTo('没了', 1, up, down)).toBe('1');
  });
  test('挑条件时头尾接上', () => {
    expect([cycle(0, -1, 3), cycle(2, 1, 3), cycle(0, 1, 0)]).toEqual([2, 0, 0]);
  });
});

describe('回车做什么', () => {
  const ask = { query: BLANK, q: '水温', picking: false, on: null, found: found(), semantic: false } as const;

  test('收藏里有就去看全部；收藏里没有、知识库或提示词里有就去那边', () => {
    expect(enterDoes({ ...ask, found: found({ items: six, total: 6, topics: [topic('n1', '水温')] }) })).toBe('list');
    expect(enterDoes({ ...ask, found: found({ entries: [entry('e1', '温度计')], prompts: [prompt(7)] }) })).toBe('library');
    expect(enterDoes({ ...ask, found: found({ prompts: [prompt(7)] }) })).toBe('prompts');
    expect(enterDoes(ask)).toBe('list');
  });

  test('会照意思再找的、没问成的、还没问回来的：去搜到的那一页（防：字对不上就说没有）', () => {
    const elsewhere = found({ topics: [topic('n1', '水温')] });
    expect(enterDoes({ ...ask, semantic: true, found: elsewhere })).toBe('list');
    expect(enterDoes({ ...ask, q: '手冲的水温到底要多少度才合适', found: elsewhere })).toBe('list');
    expect(enterDoes({ ...ask, found: { ...elsewhere, failed: true } })).toBe('list');
    expect(enterDoes({ ...ask, found: null })).toBe('list');
  });

  test('只放着来源、什么都没打：不动；放着分类、作者、时间的能列出来', () => {
    expect(enterDoes({ ...ask, q: '', query: { ...BLANK, source: 'x' } })).toBe('none');
    expect(enterDoes({ ...ask, q: '', query: inKb })).toBe('none');
    expect(enterDoes({ ...ask, q: '', query: { ...BLANK, source: 'x', category: 2 } })).toBe('list');
    expect(enterDoes({ ...ask, query: inKb })).toBe('library');
  });

  test('停在哪一样上就做哪一样', () => {
    expect([enterDoes({ ...ask, on: 'row' }), enterDoes({ ...ask, on: 'hint' }), enterDoes({ ...ask, picking: true })]).toEqual(['open', 'pick', 'pick']);
  });

  test('右边写的和做的一样：数得准才写几条', () => {
    const say = (one: Found | null, over: { q?: string; semantic?: boolean } = {}) => enterText('list', { q: '水温', semantic: false, ...over, found: one });
    expect(say(found({ items: six, total: 32 }))).toBe('列出全部 32 条');
    expect(say(found())).toBe('搜索');
    expect(say(null)).toBe('列出全部');
    expect(say(found({ items: six, total: null }), { semantic: true })).toBe('列出全部');
    expect(say(found({ total: 5 }), { q: '', semantic: true })).toBe('列出全部 5 条');
  });

  test('哪儿都没有才说没有；那一页还会照意思找的、没问成的不说（防：先说没有，按回车又有）', () => {
    expect(nothing(found(), BLANK, '水温', false)).toBe(true);
    expect(nothing(found({ prompts: [prompt(7)] }), BLANK, '水温', false)).toBe(false);
    expect(nothing(found(), BLANK, '水温', true)).toBe(false);
    expect(nothing(found(), inKb, '水温', true)).toBe(true);
    expect(nothing(found({ failed: true }), BLANK, '水温', false)).toBe(false);
    expect(nothing(found(), { ...BLANK, category: 2 }, '', false)).toBe(false);
  });
});

describe('一行里的两句', () => {
  test('词在题目里：下面写接着的话；不在的，下面写它出现的那一段', () => {
    const lead = '周末去爬山的装备清单，鞋和杖都写了\n背包选二十升的，水壶放侧边好拿';
    expect(itemWords(item(1, lead), ['爬山']).title).toContain('爬山');
    expect(itemWords(item(1, lead, { snippet: '杖尖换成橡胶的不打滑' }), ['橡胶']).under).toBe('杖尖换成橡胶的不打滑');
  });
  test('词靠后的从它前面一两小句写起，靠前的照原样', () => {
    const line = '一段很长的开头写了好多没有用的话先放着，后面才说到，换成橡胶的杖尖就不打滑了';
    expect(around(line, ['橡胶'])).toBe('…后面才说到，换成橡胶的杖尖就不打滑了');
    expect(around('橡胶的杖尖不打滑', ['橡胶'])).toBe('橡胶的杖尖不打滑');
    expect(around('没有这个词', ['橡胶'])).toBe('没有这个词');
  });
});
