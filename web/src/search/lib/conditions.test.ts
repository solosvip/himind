// 底下的框里放条件：从哪里打开先放好哪里的条件，能加哪几种，提示什么、挑了怎样，删除键去掉最后一个胶囊，占位字（新原型 检查/搜索面板.js、中英文空格.js）
import { describe, expect, test } from 'vitest';
import type { Author } from '../../bridge';
import { KB, kbPage } from '../../nav';
import {
  addable, BLANK, choose, dropLast, options, placeholder, queryHere, remove, resultSource, suggest, suggestionName, type PickData, type Conditions,
} from './conditions';

const author = (id: string, name: string, initials: string, fields: Partial<Author> = {}): Author => ({
  id, name, handle: id, avatar: null, initials, letter: 'A', count: 1, lastSaved: new Date(2026, 9, 1), pinned: false, ...fields,
});
const amu = author('amu_tools', '工具箱阿木', 'gjxam', { count: 30 });
const data: PickData = {
  sources: [{ id: 'x', name: 'X', hasAuthors: true }],
  categories: [{ id: 1, name: '生图提示词', initials: 'sttsc', icon: null, parent: null }, { id: 2, name: '工具', initials: 'gj', icon: null, parent: null }],
  authors: [
    { source: 'x', author: author('ada', 'Ada 阿木粉丝', 'aamfs', { count: 50 }) },
    { source: 'x', author: amu },
    { source: 'x', author: author('bob', 'Bob', 'bob', { count: 99 }) },
  ],
  semantic: false,
};
const two: PickData = { ...data, sources: [...data.sources, { id: 'video', name: '视频', hasAuthors: false }] };
const inX: Conditions = { ...BLANK, source: 'x' };
const names = { source: (id: string) => (id === 'x' ? 'X' : id === 'reddit' ? 'Reddit' : undefined), category: () => '工具', author: () => '工具箱阿木' };

// 图片、GitHub 各有自己的一套分类（图片页第 02 张）
describe('图片自己的那一套分类', () => {
  const cat = (id: number, name: string, source?: string) => ({ id, name, initials: '', icon: null, parent: null, ...(source ? { source } : {}) });
  const photos: PickData = {
    ...data,
    sources: [...data.sources, { id: 'wechat', name: '公众号', hasAuthors: true }, { id: 'image', name: '图片', hasAuthors: false }],
    categories: [cat(1, '海报'), cat(2, '工具'), cat(3, '海报', 'image'), cat(4, '仓库', 'github')],
  };
  const paths = (query: Conditions) => options('category', '', query, photos).map(suggestionName);

  test('没挑来源：同名的分得清是哪一套的，没收过东西的来源（GitHub）自己的不给；挑了来源只给它用的那一套', () => {
    expect(paths(BLANK)).toEqual(['海报', '工具', '图片 › 海报']);
    expect(paths({ ...BLANK, source: 'image' })).toEqual(['海报']);
    expect(paths(inX)).toEqual(['海报', '工具']);
  });

  test('挑了图片的分类连来源一起放上；换到用另一套的来源、去掉来源，这个分类不算了；共用的在共用的来源之间换还在', () => {
    const [, , poster] = options('category', '', BLANK, photos);
    const picked = choose(BLANK, poster!);
    expect(picked).toEqual({ ...BLANK, source: 'image', category: 3 });
    const to = (id: string) => ({ kind: 'source' as const, source: photos.sources.find((one) => one.id === id)! });
    // 防：来源是 X、分类是图片的「海报」，搜出来永远是空的
    expect(choose(picked, to('x')).category).toBeNull();
    expect(remove(picked, 'source')).toEqual(BLANK);
    expect(choose({ ...inX, category: 2 }, to('wechat')).category).toBe(2);
    expect(choose({ ...inX, category: 2 }, to('image')).category).toBeNull();
    expect(remove({ ...inX, category: 2 }, 'source').category).toBe(2);
  });
});

describe('从哪里打开，框里先放好哪里的条件', () => {
  test('X 的全部、分类页、作者页、结果页各带各的；废纸篓、作者目录、设置没有（放大镜不出）', () => {
    expect(queryHere({ source: 'x', path: [] })).toEqual(inX);
    expect(queryHere({ source: 'x', path: ['分类', '2'] })).toEqual({ ...inX, category: 2 });
    expect(queryHere({ source: 'x', path: ['作者', 'amu_tools'] })).toEqual({ ...inX, author: 'amu_tools' });
    expect(queryHere({ source: 'x', path: ['搜索', 'q=%E8%AF%8D&%E6%97%B6%E9%97%B4=%E6%9C%AC%E5%91%A8'] })).toEqual({ ...inX, q: '词', time: '本周' });
    for (const path of [['废纸篓'], ['作者']]) expect(queryHere({ source: 'x', path })).toBeNull();
    expect(queryHere({ source: '设置', path: ['通用'] })).toBeNull();
  });

  test('知识库的哪一页都是「知识库」，找到的那一页带着那句话；它里面不分来源、分类、作者、时间', () => {
    const inKb = { ...BLANK, source: KB };
    for (const path of [[], ['topic', 'n1'], ['recent']]) expect(queryHere(kbPage(path))).toEqual(inKb);
    expect(queryHere(kbPage(['find', '水温']))).toEqual({ ...inKb, q: '水温' });
    expect(addable(inKb, two)).toEqual([]);
    expect(suggest('阿木', null, inKb, data)).toEqual([]);
    expect(placeholder(inKb, null, names)).toBe('在知识库中搜索');
  });

  test('全部来源一起搜的结果页（搜索第 08 张）：带着词和条件，框里没有来源胶囊（防：胶囊上写「全部来源」，像是有个叫这个的来源）', () => {
    expect(queryHere({ source: '全部来源', path: ['搜索', 'q=%E8%AF%8D&%E6%97%B6%E9%97%B4=%E6%9C%AC%E5%91%A8'] })).toEqual({ ...BLANK, q: '词', time: '本周' });
  });
});

describe('回车去哪个来源的结果页（搜索第 08 张）', () => {
  test('挑了来源去它的；没挑：只收过一个来源时是眼前那个（现在只有 X），收过几个时是全部来源一起搜', () => {
    expect(resultSource(inX, two, 'x')).toBe('x');
    expect(resultSource({ ...BLANK, source: 'video' }, two, 'x')).toBe('video');
    expect(resultSource(BLANK, data, 'x')).toBe('x');
    expect(resultSource(BLANK, two, 'x')).toBe('全部来源');
  });
});

describe('能加哪几种', () => {
  test('X 里能加分类、作者、收藏时间（来源已经定了）；挑过的不再给', () => {
    expect(addable(inX, data)).toEqual(['category', 'author', 'time']);
    expect(addable({ ...inX, category: 1, time: '今天' }, data)).toEqual(['author']);
  });

  test('只收过一个来源：搜全部也不给「＋来源」；收过两个才给', () => {
    expect(addable(BLANK, data)).toEqual(['category', 'author', 'time']);
    expect(addable(BLANK, two)).toEqual(['source', 'category', 'author', 'time']);
  });

  test('没有作者的来源（自己拖进来的视频）不给「＋作者」；来源已经挑了不再给「＋来源」（要换先去掉）', () => {
    expect(addable({ ...BLANK, source: 'video' }, two)).toEqual(['category', 'time']);
  });
});

describe('提示什么', () => {
  test('挑作者时打拼音首字母「gj」筛出「工具箱阿木」排第一', () => {
    expect(options('author', 'gj', inX, data).map(suggestionName)[0]).toBe('工具箱阿木');
  });

  test('挑分类时打拼音首字母「sttsc」「tsc」也筛得出「生图提示词」（第 19 张工单）', () => {
    expect(options('category', 'sttsc', inX, data).map((one) => one.kind === 'category' && one.category.name)).toEqual(['生图提示词']);
    expect(options('category', 'tsc', inX, data).map((one) => one.kind === 'category' && one.category.name)).toEqual(['生图提示词']);
  });

  test('作者：名字、拼音打头对得上的、置顶的在前，再按收藏多少；挑过的不再给', () => {
    expect(options('author', '', inX, data).map(suggestionName)).toEqual(['Bob', 'Ada 阿木粉丝', '工具箱阿木']);
    expect(options('author', '阿木', inX, data).map(suggestionName)).toEqual(['Ada 阿木粉丝', '工具箱阿木']);
    expect(options('author', 'g', inX, data).map(suggestionName)[0]).toBe('工具箱阿木');
    expect(options('author', '', { ...inX, author: 'bob' }, data).map(suggestionName)).not.toContain('Bob');
  });

  test('直接打「提示词」：提示里有名字对得上的分类；回车前不自动挑（防：一打字就被当成分类）', () => {
    expect(suggest('提示词', null, inX, data).map(suggestionName)).toContain('生图提示词');
  });

  test('@ 开头只给作者，# 开头只给分类', () => {
    const atAmu = suggest('@阿木', null, BLANK, data);
    expect(atAmu.length).toBeGreaterThan(0);
    expect(atAmu.every((one) => one.kind === 'author' && one.author.name.includes('阿木'))).toBe(true);
    expect(suggest('#', null, BLANK, data).map(suggestionName)).toEqual(['生图提示词', '工具']);
  });

  test('打「sgy」提示收藏时间「上个月」；只有一个来源时不提示来源', () => {
    expect(suggest('sgy', null, BLANK, data).map(suggestionName)).toContain('上个月');
    expect(suggest('x', null, BLANK, data).some((one) => one.kind === 'source')).toBe(false);
    expect(suggest('视', null, BLANK, two).map(suggestionName)).toContain('视频');
  });

  test('没打字、也不在挑：什么都不列', () => {
    expect(suggest('  ', null, BLANK, data)).toEqual([]);
  });
});

describe('挑了、去掉', () => {
  test('挑作者：连带它的来源；换了来源，作者不算了；去掉来源，作者跟着去掉', () => {
    const picked = choose(BLANK, options('author', 'gj', BLANK, data)[0]!);
    expect(picked).toEqual({ ...BLANK, source: 'x', author: 'amu_tools' });
    expect(choose(picked, { kind: 'source', source: two.sources[1]! })).toEqual({ ...BLANK, source: 'video', author: null });
    expect(remove(picked, 'source')).toEqual(BLANK);
  });

  test('光标在最前面按删除键：从后往前一个个去掉（时间、作者、分类、来源）', () => {
    let query: Conditions | null = { ...BLANK, source: 'x', category: 1, author: 'amu_tools', time: '今天' };
    const left: string[][] = [];
    while ((query = dropLast(query))) left.push(Object.entries(query).filter(([key, value]) => key !== 'q' && value !== null && value !== false).map(([key]) => key).sort());
    expect(left).toEqual([['author', 'category', 'source'], ['category', 'source'], ['source'], []]);
    expect(dropLast(BLANK)).toBeNull();
  });
});

test('占位字说清楚会在哪里搜；把来源名字拼进句子时中英文之间空一格', () => {
  expect(placeholder(inX, null, names)).toBe('在 X 中搜索');
  expect(placeholder({ ...BLANK, source: 'reddit' }, null, names)).toBe('在 Reddit 中搜索');
  expect(placeholder({ ...inX, category: 2 }, null, names)).toBe('在「工具」中搜索');
  expect(placeholder({ ...inX, author: 'amu_tools' }, null, names)).toBe('在「工具箱阿木」的内容中搜索');
  expect(placeholder({ ...BLANK, time: '本周' }, null, names)).toBe('在本周收藏的内容中搜索');
  expect(placeholder(BLANK, null, names)).toBe('搜索、提问，或者让它整理');
  expect(placeholder(inX, 'author', names)).toBe('选择作者，可输入文字筛选');
});
