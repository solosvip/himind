// 分类换图标的格式（待定第 32 张）：后台照样例写的网页读得懂，网页发的和样例一样（app/Tests/Samples/WindowMessages.json，Swift 那边照同一份核对）。
import { describe, expect, test } from 'vitest';
import samples from '../../../../app/Tests/Samples/WindowMessages.json';
import { categorySet, OWN_CATEGORIES, parseCategories, parseCategory } from './categoryProtocol';
import { createShell, type Transport } from './shell';

describe('分类的图标', () => {
  test('后台回的分类：挑过图标的读出图标名，没挑过的（不写 icon）是 null；icon 不是字也不是 null 就整个不认', () => {
    expect(parseCategory(samples.categoryWithIcon)).toEqual({ id: 3, name: '写作方法', initials: 'xzff', icon: 'note', parent: null });
    expect(parseCategory(samples.category)).toEqual({ id: 3, name: '写作方法', initials: 'xzff', icon: null, parent: null });
    expect(parseCategory({ ...samples.category, icon: null })?.icon).toBeNull();
    expect(parseCategory({ ...samples.category, icon: 3 })).toBeNull();
  });

  test('网页发的换上、改回自动配和样例一样（编号是发的第几条，不比）', () => {
    const sent: object[] = [];
    const transport: Transport = { post: (message) => sent.push(message), listen: () => {} };
    const shell = createShell(transport);
    void shell.categories.setIcon(3, 'note');
    void shell.categories.setIcon(3, null);
    const web = samples.webToShell;
    const mine = sent.slice(-2);
    (['setCategoryIcon', 'autoCategoryIcon'] as const).forEach((name, index) => expect({ ...mine[index], id: web[name].id }).toEqual(web[name]));
  });
});

// 图片、GitHub 各有自己的一套分类（图片页第 02 张）
describe('各有一套的分类', () => {
  test('哪几个来源有自己一套，和后台认的一样；名单里写着是哪个来源的，共用的没有这一项；写坏了整份不认', () => {
    expect(OWN_CATEGORIES).toEqual(samples.categorySets.own);
    expect([categorySet('image'), categorySet('x')]).toEqual(['image', null]);
    expect(parseCategories(samples.categorySets)?.map((one) => one.source)).toEqual([undefined, 'image']);
    expect(parseCategory({ ...samples.category, source: 3 })).toBeNull();
  });

  test('在图片里新建：写明建在图片那一套里，和样例一样；共用的不写', () => {
    const sent: { body?: string }[] = [];
    const shell = createShell({ post: (message) => sent.push(message as { body?: string }), listen: () => {} });
    void shell.categories.create('海报', undefined, 'image');
    const sample = samples.webToShell.createImageCategory;
    expect({ ...sent.at(-1), id: sample.id }).toEqual(sample);
    void shell.categories.create('海报');
    expect(sent.at(-1)?.body).toBe('{"name":"海报"}');
  });
});

// 分类再分一层（快速决策和技能第 09 张）
describe('子分类', () => {
  test('后台回的名单：子分类写着在谁下面，最上层的是 null；parent 不是编号就整份不认', () => {
    expect(parseCategories(samples.categoryTree)?.map((one) => [one.name, one.parent])).toEqual([['写作方法', null], ['标题', 3]]);
    expect(parseCategory({ ...samples.category, parent: '3' })).toBeNull();
  });

  test('分类说明：写了的读得出来，没写的没有这一项；写上、删掉发的和样例一样（快速决策和技能第 05 张）', () => {
    expect(parseCategory(samples.categoryWithNote)?.note).toBe('收怎么写的，不收写好的文章');
    expect('note' in parseCategory(samples.category)!).toBe(false);
    expect(parseCategory({ ...samples.category, note: 3 })).toBeNull();
    const sent: object[] = [];
    const shell = createShell({ post: (message) => sent.push(message), listen: () => {} });
    const before = sent.length;
    void shell.categories.setNote(3, '收怎么写的，不收写好的文章');
    void shell.categories.setNote(3, null);
    const web = samples.webToShell;
    (['setCategoryNote', 'clearCategoryNote'] as const).forEach((name, index) => expect({ ...sent[before + index], id: web[name].id }).toEqual(web[name]));
  });

  test('网页发的建子分类、挪进去、挪回最上层、连子分类一起删和样例一样；不带这两样时不多写', () => {
    const sent: object[] = [];
    const shell = createShell({ post: (message) => sent.push(message), listen: () => {} });
    const before = sent.length;
    void shell.categories.create('标题', 3);
    void shell.categories.move(4, 3);
    void shell.categories.move(4, null);
    void shell.categories.remove(3, true);
    void shell.categories.create('写作方法');
    void shell.categories.remove(3);
    const web = samples.webToShell;
    const names = ['createSubcategory', 'moveCategory', 'liftCategory', 'removeCategoryTree', 'createCategory', 'removeCategory'] as const;
    names.forEach((name, index) => expect({ ...sent[before + index], id: web[name].id }).toEqual(web[name]));
  });
});
