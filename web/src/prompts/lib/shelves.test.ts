import { describe, expect, test } from 'vitest';
import type { Prompt, PromptCategory } from '../../bridge';
import { termsOf } from './match';
import { choose, modelsOf, shelfName, shelvesOf } from './shelves';

const NOW = new Date('2026-12-28T10:00:00+08:00'), DAY = 86_400_000;
const category = (id: number, name: string, over: Partial<PromptCategory> = {}): PromptCategory =>
  ({ id, kind: 'image', name, rest: false, own: false, ...over });
const categories = [category(1, '食物'), category(2, '海报'), category(9, '其他', { rest: true })];
const prompt = (id: number, days: number, over: Partial<Prompt> = {}): Prompt => ({
  id, kind: 'image', category: 1, filed: false, title: `第 ${id} 条`, line: null, text: 'a bowl of rain', foreign: false, chinese: null, translation: null,
  model: null, references: 0, slots: [], segments: [], media: [], item: id, source: 'x', author: '作者', handle: null, url: '', published: null,
  saved: new Date(NOW.getTime() - days * DAY), starred: false, heard: null, collection: null, steps: [], trashed: null, ...over,
});
const many = (count: number, days: number, over?: Partial<Prompt>, from = 100) => Array.from({ length: count }, (_, k) => prompt(from + k, days, over));
const told = (some: ReturnType<typeof shelvesOf>) => some.map((one) => [one.key, one.prompts.length]);

describe('怎么分组', () => {
  test('七天里的在「最近」，满七天落到它的分类里；一条只在一处；空的分类不列', () => {
    const some = [...many(5, 6.9), ...many(16, 7.1, {}, 200), ...many(3, 30, { category: 9 }, 300)];
    expect(told(shelvesOf(some, categories, false, NOW))).toEqual([['recent', 5], [1, 16], [9, 3]]);
  });

  test('文字没有「最近」：才存的也直接在它的分类里（防：一周里存的全挤在「最近」，等于没分）', () => {
    const words = { kind: 'text' as const };
    expect(told(shelvesOf([...many(12, 1, words), ...many(8, 30, { ...words, category: 2 }, 200)], categories, false, NOW))).toEqual([[1, 12], [2, 8]]);
  });

  test('自己放进一个分类的，才存的也直接在那一组（防：放进「海报」，点开「海报」却没有它）', () => {
    const some = [...many(3, 1), prompt(1, 1, { category: 2, filed: true }), ...many(20, 30, {}, 200)];
    expect(told(shelvesOf(some, categories, false, NOW))).toEqual([['recent', 3], [1, 20], [2, 1]]);
  });

  test('自己建的空着也列（防：刚建好就不见了，也没法往里挪）', () => {
    const some = [...categories.slice(0, 2), category(31, '水彩', { own: true }), categories[2]!];
    expect(told(shelvesOf(many(20, 30), some, false, NOW))).toEqual([[1, 20], [31, 0]]);
  });

  test('还不到二十条、正在搜、正在筛：一整面，不分（防：只有三条也分成三组）', () => {
    expect(told(shelvesOf(many(19, 30), categories, false, NOW))).toEqual([[null, 19]]);
    expect(told(shelvesOf(many(30, 30), categories, true, NOW))).toEqual([[null, 30]]);
    expect(shelvesOf([], categories, false, NOW)).toEqual([]);
  });

  test('视频、前端一格一样大，到四十格才分（防：一组就三五条，每组后面空出半排）', () => {
    const film = { kind: 'video' as const };
    expect(told(shelvesOf(many(39, 30, film), categories, false, NOW))).toEqual([[null, 39]]);
    expect(told(shelvesOf(many(40, 30, film), categories, false, NOW))).toEqual([[1, 40]]);
  });

  test('分类刚删掉、名单还没跟上的，先放在最后一组，不凭空少掉', () => {
    expect(told(shelvesOf([...many(20, 30), prompt(1, 30, { category: 77 })], categories, false, NOW))).toEqual([[1, 20], [9, 1]]);
  });
});

describe('合集算一格', () => {
  const its = (days: number, ...each: number[]) =>
    each.map((category, k) => prompt(500 + k, days, { url: 'https://example.com/set', collection: '二十四节气的画', category }));
  const cells = (some: ReturnType<typeof shelvesOf>) => some.map((one) => [one.key, one.cells.length]);

  test('够二十格才分；七天里的整个在「最近」，写的还是几条提示词（防：存一篇给二十四条的，整面墙忽然分了组）', () => {
    const set = its(1, ...Array<number>(24).fill(1));
    expect(cells(shelvesOf([...set, ...many(18, 30)], categories, false, NOW))).toEqual([[null, 19]]);
    const some = shelvesOf([...set, ...many(19, 30)], categories, false, NOW);
    expect([cells(some), told(some)]).toEqual([[['recent', 1], [1, 19]], [['recent', 24], [1, 19]]]);
  });

  test('满七天，整个去里面最多的那个分类（防：一篇散在三个分类里）；搜着、筛着的不收，搜到哪条露哪条', () => {
    const set = its(30, 1, 2, 2, 9);
    expect(cells(shelvesOf([...set, ...many(20, 30)], categories, false, NOW))).toEqual([[1, 20], [2, 1]]);
    expect(shelvesOf(set, categories, true, NOW)[0]!.cells).toEqual(set);
  });
});

describe('挑哪些', () => {
  const some = [
    prompt(1, 1, { title: '雨夜的面馆', starred: true, model: 'GPT Image 2' }), prompt(2, 2, { category: 2, model: 'Seedream' }),
    prompt(3, 3, { kind: 'text', line: '把会议录音整理成待办' }), prompt(4, 4, { text: '旧港的雨夜', model: 'GPT Image 2' }),
  ];
  const ids = (over: Partial<Parameters<typeof choose>[2]>, stay?: Set<number>, kind: Prompt['kind'] = 'image') =>
    choose(some, kind, { terms: [], starred: false, model: null, ...over }, categories, stay).map((one) => one.id);

  test('题目、全文、模型、分类、那句说明都能搜', () => {
    expect(ids({ terms: termsOf('雨夜') })).toEqual([1, 4]);
    expect(ids({ terms: termsOf('海报') })).toEqual([2]);
    expect(ids({ terms: termsOf('seedream') })).toEqual([2]);
    expect(ids({ terms: termsOf('会议 待办') }, undefined, 'text')).toEqual([3]);
  });

  test('只看标星、只看一个模型的，和搜的一起算；留在原处的算上', () => {
    expect([ids({ starred: true }), ids({ model: 'GPT Image 2' }), ids({ model: 'GPT Image 2', terms: termsOf('旧港') })]).toEqual([[1], [1, 4], [4]]);
    expect(ids({ starred: true }, new Set([2]))).toEqual([1, 2]);
  });

  test('一套的前几步平时不露，搜着、只看标星时一条条露出来（防：想单独拿一张参考图，怎么都找不到）', () => {
    const some = [prompt(1, 1, { steps: [2, 3] }), prompt(2, 1, { starred: true }), prompt(3, 1, { title: '纸船三视图' })];
    const got = (q: string, starred = false) => choose(some, 'image', { terms: termsOf(q), starred, model: null }, categories).map((one) => one.id);
    expect([got(''), got('纸船'), got('', true)]).toEqual([[1], [3], [2]]);
  });

  test('模型用得多的在前，没写明的不算；组叫什么照分类现在的名字', () => {
    expect(modelsOf(some, 'image')).toEqual([{ name: 'GPT Image 2', count: 2 }, { name: 'Seedream', count: 1 }]);
    expect([shelfName('recent', categories), shelfName(2, categories), shelfName(77, categories)]).toEqual(['最近', '海报', '']);
  });
});
