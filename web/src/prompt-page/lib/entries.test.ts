import { expect, test } from 'vitest';
import type { Prompt } from '../../bridge';
import type { Bundle, ComingItem, Shelf } from '../../prompts';
import { groupsOf, openOf, stopsOf, withHome } from './entries';

const prompt = (id: number) => ({ id }) as Prompt;
const SET: Bundle = { key: '甲', name: '二十四节气的画', prompts: [prompt(2), prompt(3)] };
const shelves: Shelf[] = [{ key: 'recent', name: '最近', cells: [prompt(1), SET, prompt(4)], prompts: [1, 2, 3, 4].map(prompt) }];
const coming: ComingItem[] = [{ item: 9, phase: 'finding', problem: null, kind: 'image', cover: null }];

test('一格格往下：合集自己一格，摊开着的后面接着里面的；正在来的摆在最前面，换条时不停在它上面', () => {
  const stops = (...spread: string[]) => stopsOf(groupsOf(shelves, coming, spread)).map(openOf);
  expect(stops()).toEqual([1, '甲', 4]);
  expect(stops('甲')).toEqual([1, '甲', 2, 3, 4]);
  const [group] = groupsOf(shelves, coming, []);
  expect([group!.entries.map((one) => one.key), group!.count]).toEqual([['c9', 'p1', 'b甲', 'p4'], 4]);
});

test('要看的那条收在没摊开的合集里，把合集也摊开（防：点「查看」，说去看它，眼前却没有它）；不用添的回原来那一份', () => {
  const none: string[] = [], open = ['甲'];
  expect(withHome(none, shelves, 3)).toEqual(['甲']);
  expect([withHome(none, shelves, 1), withHome(none, shelves, '甲'), withHome(none, shelves, null)].every((one) => one === none)).toBe(true);
  expect(withHome(open, shelves, 3)).toBe(open);
});
