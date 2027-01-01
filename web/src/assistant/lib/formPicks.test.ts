// 摆出来的一屏：一开始什么样、点一下怎么变、点了哪一件下面跟着换、按钮写什么、交出去哪几样，打的一句算问话还是跟着一起交。
import { expect, test } from 'vitest';
import type { AssistantForm, AssistantRef, FormBlock } from '../../bridge';
import { asksBack, countOf, handed, pressed, sendOf, shownOf, startOf } from './formPicks';

const ref: AssistantRef = { key: 'x/1', kind: 'item', title: '纸船怎么折', id: 1, author: null, source: 'x' };
const choice = (id: string, suggested = false, alone: string | null = null) => ({ id, text: id, makes: null, note: null, suggested, alone });
const why: FormBlock = {
  kind: 'labels', id: 'why', title: '为什么收', note: null, labels: [{ id: '2', text: '照着做', on: true }, { id: '3', text: '好工具', on: false }],
      others: [{ id: '9', text: '好玩', on: false }],
};
const use: FormBlock = { kind: 'choices', id: 'use', title: '以后做什么事用得上它', choices: [choice('fold', true), choice('gift'), choice('none', false, '不写')] };
const item = (id: string, on: boolean, when: string[]) => ({ id, ref, relation: 'adds' as const, note: '', on, when });
const items: FormBlock = { kind: 'items', id: 'with', title: '从收藏里补上的',
    items: [item('a', true, ['fold']), item('b', true, ['gift']), item('c', false, ['fold', 'gift'])] };
const gaps: FormBlock = { kind: 'gaps', id: 'gaps', title: '收藏里还缺的', gaps: [{ text: '用多厚的纸', when: ['gift'] }] };
const pages: FormBlock = {
  kind: 'pages', id: 'page', title: '写到知识树上', pages: [{ id: 'fold', title: '折纸船', note: '', when: ['fold'] },
      { id: 'gift', title: '送手工', note: '', when: ['gift'] }],
};
const form: AssistantForm = { id: 7, send: '写', rest: '按推荐写', blocks: [why, use, items, gaps, pages] };
const after = (...steps: [FormBlock, string][]) => steps.reduce((now, [block, id]) => pressed(now, block, id), startOf(form));
/** 摆着的收藏、没讲到的、几页 */
const seen = (...steps: [FormBlock, string][]) => shownOf(form, after(...steps)).flatMap((one): (string | number)[] =>
  (one.kind === 'items' ? [one.items.map((it) => it.id).join('')] : one.kind === 'gaps' ? [one.gaps.length] : one.kind === 'pages'
      ? [one.pages.map((it) => it.id).join('、')] : []));

test('一摆出来：胶囊、收藏照助手弄好的，推荐的那件没替他勾（防：他没点的当成他选的）', () => {
  expect(startOf(form)).toEqual({ picks: { why: ['2'], use: [], with: ['a', 'b'], gaps: [], page: [] }, touched: [] });
  expect(countOf(form, startOf(form))).toBe(0);
});

test('点一下勾上、再点去掉；没列出来的胶囊挑了也一样', () => {
  expect(after([why, '9'], [why, '2']).picks.why).toEqual(['9']);
  expect(after([use, 'gift'], [use, 'fold'], [use, 'gift']).picks.use).toEqual(['fold']);
  expect(after([items, 'a']).picks.with).toEqual(['b']);
});

test('「不用写」和别的只能选一头（防：又说不写、又勾着一件，后台不知道听哪个）', () => {
  expect(after([use, 'fold'], [use, 'gift'], [use, 'none']).picks.use).toEqual(['none']);
  expect(after([use, 'none'], [use, 'gift']).picks.use).toEqual(['gift']);
});

test('点了哪一件，下面只摆它的：一样没点的照推荐的，点两件两件的都摆，不写的什么都不摆', () => {
  expect(seen()).toEqual(['ac', 'fold']);
  expect(seen([use, 'gift'])).toEqual(['bc', 1, 'gift']);
  expect(seen([use, 'gift'], [use, 'fold'])).toEqual(['abc', 1, 'fold、gift']);
  expect(seen([use, 'none'])).toEqual([]);
});

test('交出去的只有摆着的（防：他没看见的一条收藏，勾着就写进了那一页）', () => {
  expect(handed(form, startOf(form)).picks).toEqual({ why: ['2'], use: [], with: ['a'], gaps: [], page: [] });
  expect(handed(form, after([use, 'gift'])).picks.with).toEqual(['b']);
  expect(handed(form, after([use, 'none'])).picks.with).toEqual([]);
});

test('按钮写什么：一样没点的按推荐，点了、打了字的是写，只点了「不用写」的写不写', () => {
  expect([sendOf(form, startOf(form), ''), sendOf(form, startOf(form), '写短一点'), sendOf(form, after([use, 'gift']), '')]).toEqual(['按推荐写', '写', '写']);
  expect([sendOf(form, after([why, '3'], [items, 'a']), ''), sendOf(form, after([use, 'none']), '')]).toEqual(['按推荐写', '不写']);
});

test('动过的记一回就够，去掉的也算动过（防：他特意去掉的一条，后台当成他没看）', () => {
  expect(after([items, 'a'], [use, 'fold'], [use, 'fold']).touched).toEqual(['with/a', 'use/fold']);
});

test('「已选几项」只数他点的那几件，胶囊、收藏不算', () => {
  expect(countOf(form, after([why, '3'], [use, 'fold'], [use, 'gift'], [items, 'c']))).toBe(2);
});

test('问它的先答，吩咐和自己的想法跟着点好的一起交（防：写一句「只要折法」，它当成问话答一通，一页没写）', () => {
  for (const q of ['平底是什么意思？', '为什么要晾干', '这两条说的一样吗', '能不能只写三步', 'which one is faster']) expect(asksBack(q), q).toBe(true);
  for (const q of ['只要折法', '我觉得先晾干更要紧', '别写贵的纸', '写短一点', '补一句：我用的是报纸']) expect(asksBack(q), q).toBe(false);
});
