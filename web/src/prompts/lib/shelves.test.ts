import { describe, expect, test } from 'vitest';
import type { Prompt, PromptCategory } from '../../bridge';
import { termsOf } from './match';
import { choose, modelsOf, shelfName, shelvesOf } from './shelves';

const NOW = new Date('2026-12-28T10:00:00+08:00'), DAY = 86_400_000;
const categories: PromptCategory[] = [{ id: 1, kind: 'image', name: '食物' }, { id: 2, kind: 'image', name: '海报' }, { id: 9, kind: 'image', name: '其他' }];
const prompt = (id: number, days: number, over: Partial<Prompt> = {}): Prompt => ({
  id, kind: 'image', category: 1, title: `第 ${id} 条`, line: null, text: 'a bowl of rain', translation: null, model: null,
  references: 0, slots: [], segments: [], media: [], item: id, source: 'x', author: '作者', handle: null, url: '', published: null,
  saved: new Date(NOW.getTime() - days * DAY), starred: false, heard: null, ...over,
});
const many = (count: number, days: number, over?: Partial<Prompt>, from = 100) => Array.from({ length: count }, (_, k) => prompt(from + k, days, over));
const told = (some: ReturnType<typeof shelvesOf>) => some.map((one) => [one.key, one.prompts.length]);

describe('怎么分组', () => {
  test('七天里的在「最近」，满七天落到它的分类里；一条只在一处；空的分类不列', () => {
    const some = [...many(5, 6.9), ...many(16, 7.1, {}, 200), ...many(3, 30, { category: 9 }, 300)];
    expect(told(shelvesOf(some, categories, false, NOW))).toEqual([['recent', 5], [1, 16], [9, 3]]);
  });

  test('还不到二十条、正在搜、正在筛：一整面，不分（防：只有三条也分成三组）', () => {
    expect(told(shelvesOf(many(19, 30), categories, false, NOW))).toEqual([[null, 19]]);
    expect(told(shelvesOf(many(30, 30), categories, true, NOW))).toEqual([[null, 30]]);
    expect(shelvesOf([], categories, false, NOW)).toEqual([]);
  });

  test('分类刚删掉、名单还没跟上的，先放在最后一组，不凭空少掉', () => {
    expect(told(shelvesOf([...many(20, 30), prompt(1, 30, { category: 77 })], categories, false, NOW))).toEqual([[1, 20], [9, 1]]);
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

  test('模型用得多的在前，没写明的不算；组叫什么照分类现在的名字', () => {
    expect(modelsOf(some, 'image')).toEqual([{ name: 'GPT Image 2', count: 2 }, { name: 'Seedream', count: 1 }]);
    expect([shelfName('recent', categories), shelfName(2, categories), shelfName(77, categories)]).toEqual(['最近', '海报', '']);
  });
});
