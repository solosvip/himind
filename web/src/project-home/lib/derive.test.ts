import { describe, expect, test } from 'vitest';
import type { Category, HomeFacts, Item } from '../../bridge';
import { deriveHome, type HomeInput } from './derive';
import { parseProjectLink } from './link';
import { createFinder, indexWords, type Words } from './match';
import { monthKey, monthsCue } from './timeCue';

const BLANK: Words = {
  name: [], line: [], tags: [], aliases: [], owner: [], category: [], language: [],
  abilities: [], scenes: [], usage: [], topics: [], description: [], about: [],
};
const CATEGORIES = [{ id: 1, name: '内容', parent: null }, { id: 2, name: '开发', parent: null }, { id: 3, name: '命令行', parent: 2 }] as unknown as Category[];
// 编号、名字、那句话、放在哪、哪个月收的
const ROWS = [
  [6, 'auto-subs', '给视频自动加字幕', [1], 11], [5, 'clip-kit', '本地剪辑视频', [1], 11], [4, 'yt-grab', '下载视频的命令行', [3], 10],
  [3, 'rip', '搜索文件内容', [3, 2], 9], [2, 'notes', '写笔记', [], 9], [1, 'old', '写日记', [2], 1],
] as const;
const items = ROWS.map(([id, lead, , homes, month]): Item => ({
  id, source: 'github', url: '', authorId: 'a', authorHandle: 'Moyu', authorName: 'Moyu', avatar: null, lead, media: [], stats: null, needsCompletion: false,
  read: id !== 5, starred: id === 1, trashed: false, categories: [...homes], savedAt: new Date(2026, month, 3), publishedAt: new Date(0),
}));
const fact = (id: number, more: Partial<HomeFacts> = {}): HomeFacts => ({
  id, description: null, topics: [], license: null, intro: null, state: null, fresh: false, ...more,
});

function derive({ text = '', range = null, weakOpen = false, ...more }: Partial<HomeInput> & Partial<HomeInput['query']> = {}) {
  return deriveHome({
    items, facts: new Map(), categories: CATEGORIES,
    find: createFinder(ROWS.map(([id, name, line]) => indexWords(id, { ...BLANK, name: [name], line: [line] }))),
    query: { text, range, weakOpen }, similar: { text: '', phase: 'off', ids: [] }, today: new Date(2026, 11, 9), ...more,
  });
}
const shape = (view: ReturnType<typeof derive>) => view.groups.map((group) => [group.key, group.items.map((one) => one.id)]);

describe('GitHub 首页的墙上该有什么（GitHub这条线第 11 张）', () => {
  test('什么都没给：全在一堆，新的在前，写月份；分类的个数连子分类一起、同时在两个里的不重复数', () => {
    const view = derive();
    expect(shape(view)).toEqual([['main', [6, 5, 4, 3, 2, 1]]]);
    expect(view.groups[0]).toMatchObject({ months: true });
    expect(view).toMatchObject({ narrowed: false, count: 6, total: 6, countAll: 6, lit: null });
    expect(Object.fromEntries(view.counts)).toEqual({ 1: 2, 2: 3, 3: 2, none: 1 });
    expect(view.months.get(monthKey(new Date(2026, 11, 1)))).toBe(2);
  });

  test('找「视频 字幕」：对得上的在前，沾边的另一堆收着、点开才摆出来', () => {
    const view = derive({ text: '视频 字幕' });
    expect(shape(view)).toEqual([['main', [6]], ['weak', [5, 4]]]);
    expect(view.items.map((one) => one.id)).toEqual([6]);
    expect(view.groups[1]).toMatchObject({ heading: '部分匹配的 2 个', folds: true, collapsed: true });
    expect(derive({ text: '视频 字幕', weakOpen: true }).items.map((one) => one.id)).toEqual([6, 5, 4]);
  });

  test('带着时间找；分类条上的数跟着变，没有的不在表里；时间轴还照全部时间亮（防：选了一个月，别的月份全变成没有）', () => {
    const view = derive({ text: '上个月 视频' });
    expect(shape(view)).toEqual([['main', [4]]]);
    expect(view).toMatchObject({ rest: '视频', time: { label: '2026 年 11 月' }, countAll: 1 });
    expect([view.counts.get(1), view.counts.get(3)]).toEqual([undefined, 1]);
    expect([...view.lit!.values()]).toEqual([2, 1]);
  });

  test('时间轴上拖的一段比话里说的优先', () => {
    const january = monthKey(new Date(2026, 1, 1));
    expect(shape(derive({ text: '上个月', range: monthsCue(january, january) }))).toEqual([['main', [1]]]);
  });

  test('停在一个分类：连它的子分类；尚未归类；未读里读过的先留着', () => {
    expect(shape(derive({ category: 2 }))).toEqual([['main', [4, 3, 1]]]);
    expect(shape(derive({ category: 'none' }))).toEqual([['main', [2]]]);
    expect(shape(derive({ filter: 'unread' }))).toEqual([['main', [5]]]);
    expect(shape(derive({ filter: 'unread', kept: new Set([6]) }))).toEqual([['main', [6, 5]]]);
  });

  test('刚收进来的单独在最上面，写着介绍写到哪了；一找东西、一换分类就和大家在一起', () => {
    const facts = new Map([[6, fact(6, { fresh: true, state: { phase: 'waiting', problem: null } })], [5, fact(5, { fresh: true })]]) as HomeInput['facts'];
    const view = derive({ facts });
    expect(shape(view)).toEqual([['fresh', [6, 5]], ['main', [4, 3, 2, 1]]]);
    expect(view.groups[0]).toMatchObject({ heading: '新收藏的 2 个项目', note: '1 个正在生成介绍', action: '归入全部' });
    expect(shape(derive({ facts, text: '视频' }))[0]![0]).toBe('main');
    expect(shape(derive({ facts, category: 1 }))).toEqual([['main', [6, 5]]]);
  });

  test('意思相近的摆在最后、已经摆着的不重复；在找的时候说一声；字面上一个都没有时它当主角', () => {
    const similar = { text: '字幕', phase: 'done' as const, ids: [6, 2, 1] };
    expect(shape(derive({ text: '字幕', similar }))).toEqual([['main', [6]], ['similar', [2, 1]]]);
    expect(derive({ text: '字幕', similar: { ...similar, phase: 'asking', ids: [] } }).groups.at(-1)).toMatchObject({ key: 'similar', items: [] });
    expect(derive({ text: '望远镜', similar }).groups[0]!.heading).toBe('没有匹配的项目，以下 3 个意思相近');
  });

  test('贴网址：照网址认，不分大小写，不管停在哪个分类；没收过的一个都没有', () => {
    expect(shape(derive({ text: 'https://github.com/moyu/Auto-Subs?tab=readme', category: 2 }))).toEqual([['main', [6]]]);
    expect(derive({ text: 'github.com/moyu/nothing' })).toMatchObject({ groups: [], link: { owner: 'moyu', name: 'nothing' } });
    expect(['github.com/moyu', 'https://example.com/a/b', 'moyu/rip'].map(parseProjectLink)).toEqual([null, null, null]);
    expect(parseProjectLink('git clone')).toBeNull();
    expect(parseProjectLink(' https://github.com/moyu/rip.git ')).toMatchObject({ name: 'rip', url: 'https://github.com/moyu/rip' });
  });
});
