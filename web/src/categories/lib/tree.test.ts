// 分类上下两层的纯逻辑（快速决策和技能第 09 张）：名字怎么写、一条算在哪里、拖着换位、能挪到哪儿。
import { describe, expect, test } from 'vitest';
import type { Category } from '../../bridge';
import { added, branches, categoriesFor, categoryPath, childIds, homesFor, reordered, shownCategories, withChildren } from './tree';

const make = (id: number, name: string, parent: number | null = null): Category => ({ id, name, initials: '', icon: null, parent });
const LIST = [make(1, '生图提示词'), make(5, '人像', 1), make(6, '风景', 1), make(2, 'AI 工具'), make(3, '写作方法'), make(7, '标题', 3)];
const names = (list: readonly Category[]) => list.map((one) => (one.parent === null ? one.name : `› ${one.name}`));

test('每个来源列它用的那一套：图片、GitHub 只有自己的，别的来源都是共用的那几个', () => {
  const all = [...LIST, { ...make(8, '海报'), source: 'image' }, { ...make(9, '电影', 8), source: 'image' }];
  expect(names(categoriesFor('image', all))).toEqual(['海报', '› 电影']);
  expect(names(categoriesFor('github', all))).toEqual([]);
  expect(categoriesFor('x', all)).toEqual(LIST);
  expect(categoriesFor('wechat', all)).toEqual(LIST);
});

describe('写给人看', () => {
  test('子分类连着上一层写，最上层的只写自己', () => {
    expect(LIST.map((one) => categoryPath(one, LIST))).toEqual(['生图提示词', '生图提示词 › 人像', '生图提示词 › 风景', 'AI 工具', '写作方法', '写作方法 › 标题']);
  });

  test('一条既在上一层又在它的子分类里：只写子分类那个；照侧栏的顺序，没有了的不写', () => {
    expect(shownCategories([5, 2, 1, 99], LIST).map((one) => one.path)).toEqual(['生图提示词 › 人像', 'AI 工具']);
    expect(shownCategories([1], LIST).map((one) => one.path)).toEqual(['生图提示词']);
    // 防：图标是照名字自动配的，把名字改成带「›」的整条路，图标就变了
    expect(shownCategories([5], LIST)[0]!.name).toBe('人像');
  });
});

test('看一个分类连它的子分类一起看；子分类只有它自己（防：点子分类把上一层的也列出来）', () => {
  expect(withChildren(1, LIST)).toEqual([1, ...childIds(1, LIST)]);
  expect(withChildren(1, LIST)).toContain(5);
  expect(withChildren(5, LIST)).toEqual([5]);
});

test('一块一块摆：最上层的带着自己的子分类', () => {
  expect(branches(LIST).map((one) => [one.category.name, one.children.map((child) => child.name)])).toEqual([
    ['生图提示词', ['人像', '风景']],
    ['AI 工具', []],
    ['写作方法', ['标题']],
  ]);
});

describe('拖着换位', () => {
  test('上一层带着子分类一起走', () => {
    expect(names(reordered(LIST, 1, 2))).toEqual(['AI 工具', '写作方法', '› 标题', '生图提示词', '› 人像', '› 风景']);
    expect(names(reordered(LIST, 3, 0))).toEqual(['写作方法', '› 标题', '生图提示词', '› 人像', '› 风景', 'AI 工具']);
  });

  test('子分类只在自己那几个里换，别的一个不动', () => {
    expect(names(reordered(LIST, 5, 1))).toEqual(['生图提示词', '› 风景', '› 人像', 'AI 工具', '写作方法', '› 标题']);
  });
});

test('能挪到哪儿：有子分类的哪儿都不能去（不然就三层了），子分类不能挪回现在那个', () => {
  expect(homesFor(LIST[0]!, LIST)).toEqual([]);
  expect(homesFor(LIST[3]!, LIST).map((one) => one.name)).toEqual(['生图提示词', '写作方法']);
  expect(homesFor(LIST[1]!, LIST).map((one) => one.name)).toEqual(['AI 工具', '写作方法']);
});

test('刚建好的放进名单：子分类排在自己那一层最后；名单里已经有它就不再加（防：「名单变了」比新建的回话先到，侧栏出现两个一样的）', () => {
  expect(names(added(LIST, make(8, '产品图', 1)))).toEqual(['生图提示词', '› 人像', '› 风景', '› 产品图', 'AI 工具', '写作方法', '› 标题']);
  expect(names(added(LIST, make(9, '读书'))).at(-1)).toBe('读书');
  expect(added(LIST, make(2, 'AI 工具'))).toBe(LIST);
});
