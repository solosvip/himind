import { expect, test } from 'vitest';
import type { Prompt } from '../../bridge';
import type { Bundle, ComingItem, Shelf } from '../../prompts';
import { groupsOf, withHome } from './entries';

const prompt = (id: number) => ({ id }) as Prompt;
const SET: Bundle = { key: '甲', name: '二十四节气的画', prompts: [prompt(2), prompt(3)] };
const shelves: Shelf[] = [{ key: 'recent', name: '最近', cells: [prompt(1), SET, prompt(4)], prompts: [1, 2, 3, 4].map(prompt) }];
const coming: ComingItem[] = [{ item: 9, phase: 'finding', problem: null, kind: 'image', cover: null }];

test('一格格往下：合集自己一格，摊开着的带着里面的；正在来的摆在「最近」最前面，不算进条数', () => {
  const [group] = groupsOf(shelves, coming, []), [open] = groupsOf(shelves, coming, ['甲']);
  expect([group!.entries.map((one) => one.key), group!.count]).toEqual([['c9', 'p1', 'b甲', 'p4'], 4]);
  expect([group, open].map((one) => one!.entries[2]!.spread?.map(({ key }) => key))).toEqual([undefined, ['p2', 'p3']]);
});

test('没有「最近」的，正在来的单开一组；不分组的摆在这一整面最前面；一条都还没有时没有标题（防：文字那类刚存的一条，整理着的时候哪儿都看不到）', () => {
  const told = (some: Shelf[]) => groupsOf(some, coming, [], '正在整理').map((one) => [one.key, one.name, one.entries.map(({ key }) => key)]);
  const writing: Shelf = { key: 12, name: '写作', cells: [prompt(1)], prompts: [prompt(1)] };
  expect(told([writing])).toEqual([['recent', '正在整理', ['c9']], [12, '写作', ['p1']]]);
  expect(told([{ ...writing, key: null, name: '' }])).toEqual([[null, '', ['c9', 'p1']]]);
  expect(told([])).toEqual([[null, '正在整理', ['c9']]]);
});

test('要看的那条收在没摊开的合集里，把合集也摊开（防：点「查看」，说去看它，眼前却没有它）；不用添的回原来那一份', () => {
  const none: string[] = [], open = ['甲'];
  expect(withHome(none, shelves, 3)).toEqual(['甲']);
  expect([withHome(none, shelves, 1), withHome(none, shelves, null)].every((one) => one === none)).toBe(true);
  expect(withHome(open, shelves, 3)).toBe(open);
});
