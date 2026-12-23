import { expect, test } from 'vitest';
import type { Author } from '../../bridge';
import { arrange, matches, pinnedAuthors, topAuthors } from './arrange';

let n = 0;
const author = (name: string, fields: Partial<Author> = {}): Author => {
  n += 1;
  return { id: `a${n}`, name, handle: `h${n}`, avatar: null, initials: '', letter: '#', count: 1, lastSaved: new Date(2026, 9, n), pinned: false, ...fields };
};

test('按名字排：按完整拼音，同一个字母里「阿白…」全在「阿北…」前面，英文 Ada 在 Alex 前面；# 在最后', () => {
  // 防：拿首字母串比，阿北、阿白交替出现（新原型「作者按名字排」）
  const list = [
    author('阿北周刊', { letter: 'A', initials: 'abzk' }),
    author('Alex', { letter: 'A', initials: 'alex' }),
    author('阿白笔记', { letter: 'A', initials: 'abbj' }),
    author('2049 实验室', { letter: '#', initials: '2sys' }),
    author('Ada', { letter: 'A', initials: 'ada' }),
    author('白鱼', { letter: 'B', initials: 'by' }),
    author('阿北日记', { letter: 'A', initials: 'abrj' }),
  ];
  const sections = arrange(list, '', 'name');
  expect(sections.map((one) => one.letter)).toEqual(['A', 'B', '#']);
  const names = sections[0]!.authors.map((one) => one.name);
  const lastBai = names.findLastIndex((name) => name.startsWith('阿白'));
  const firstBei = names.findIndex((name) => name.startsWith('阿北'));
  expect(lastBai).toBeGreaterThanOrEqual(0);
  expect(firstBei).toBeGreaterThan(lastBai);
  expect(names.indexOf('Ada')).toBeLessThan(names.indexOf('Alex'));
});

test('筛选：名字里的字、@账号、拼音首字母都找得到；大小写不管', () => {
  const amu = author('工具箱阿木', { handle: 'Amu_Tools', initials: 'gjxam' });
  expect(matches(amu, 'gjxam')).toBe(true);
  expect(matches(amu, '阿木')).toBe(true);
  expect(matches(amu, 'amu_t')).toBe(true);
  expect(matches(amu, 'zzz')).toBe(false);
  expect(arrange([amu, author('别人', { initials: 'br' })], 'gjx', 'name').flatMap((one) => one.authors)).toEqual([amu]);
});

test('最近收藏、收藏最多：不分字母，一节几十个', () => {
  const list = Array.from({ length: 130 }, (_, i) => author(`第${i}位`, { count: i % 7, letter: 'D' }));
  const recent = arrange(list, '', 'recent');
  expect(recent.map((one) => [one.letter, one.authors.length])).toEqual([[null, 60], [null, 60], [null, 10]]);
  const flat = recent.flatMap((one) => one.authors);
  expect(flat.every((one, i) => i === 0 || flat[i - 1]!.lastSaved >= one.lastSaved)).toBe(true);
  const most = arrange(list, '', 'most').flatMap((one) => one.authors);
  expect(most.every((one, i) => i === 0 || most[i - 1]!.count >= one.count)).toBe(true);
  expect(topAuthors(list)).toHaveLength(12);
  expect(topAuthors(list)[0]!.count).toBe(6);
});

test('侧栏只列置顶的，最近收藏的在上；一个都没置顶就不列', () => {
  // 防：上千个作者全列在侧栏里
  const list = [author('甲'), author('乙', { pinned: true }), author('丙'), author('丁', { pinned: true })];
  expect(pinnedAuthors(list).map((one) => one.name)).toEqual(['丁', '乙']);
  expect(pinnedAuthors(list.filter((one) => !one.pinned))).toEqual([]);
});
