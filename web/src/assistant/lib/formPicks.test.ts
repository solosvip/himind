// 摆出来的一屏：一开始什么样、点一下怎么变、哪几样算用户自己动过的、打的一句算问话还是跟着一起交。
import { expect, test } from 'vitest';
import type { AssistantForm, AssistantRef, FormBlock } from '../../bridge';
import { asksBack, countOf, pressed, startOf } from './formPicks';

const choice = (id: string, suggested = false) => ({ id, text: id, note: null, suggested });
const ref: AssistantRef = { key: 'x/1', kind: 'item', title: '纸船怎么折', id: 1, author: null, source: 'x' };
const look: FormBlock = { kind: 'choices', id: 'look', title: '看中它什么', choices: [choice('fold', true), choice('paper')] };
const table: FormBlock = {
  kind: 'table', id: 'mind', title: '更在意哪几样', head: '折法',
  columns: [choice('quick'), choice('dry', true)], rows: [{ name: '平底', cells: ['三步', '半天'] }],
};
const items: FormBlock = {
  kind: 'items', id: 'with', title: '一起写进来的收藏',
  items: [{ id: 'a', ref, relation: 'adds', note: '', on: true }, { id: 'b', ref, relation: 'same', note: '', on: false }],
};
const page: FormBlock = { kind: 'page', id: 'page', title: '写进', pages: [{ id: 'new', title: '纸船', note: '' }, { id: 'old', title: '折纸', note: '' }] };
const form: AssistantForm = { id: 7, send: '写成一页', blocks: [look, table, items, page] };

test('一摆出来：收藏照助手勾好的，写进头一页，推荐的一样都没替他勾（防：他没点的当成他选的）', () => {
  expect(startOf(form)).toEqual({ picks: { look: [], mind: [], with: ['a'], page: ['new'] }, touched: [] });
  expect(countOf(form, startOf(form))).toBe(0);
});

test('点一下勾上、再点去掉；写进哪一页的只有一样，换过去', () => {
  const one = pressed(startOf(form), look, 'paper'), two = pressed(one, look, 'fold');
  expect(two.picks.look).toEqual(['paper', 'fold']);
  expect(pressed(two, look, 'paper').picks.look).toEqual(['fold']);
  expect(pressed(pressed(two, page, 'old'), page, 'old').picks.page).toEqual(['old']);
  expect(pressed(two, items, 'a').picks.with).toEqual([]);
});

test('动过的记一回就够，去掉的也算动过（防：他特意去掉的一条，后台当成他没看）', () => {
  const gone = pressed(pressed(pressed(startOf(form), items, 'a'), look, 'fold'), look, 'fold');
  expect(gone.touched).toEqual(['with/a', 'look/fold']);
});

test('「已选几项」只数他点的选项和表头，收藏、写进哪一页不算', () => {
  const some = [[look, 'fold'], [table, 'dry'], [items, 'b'], [page, 'old']] as const;
  expect(countOf(form, some.reduce((now, [block, id]) => pressed(now, block, id), startOf(form)))).toBe(2);
});

test('问它的先答，吩咐和自己的想法跟着点好的一起交（防：写一句「只要折法」，它当成问话答一通，一页没写）', () => {
  for (const q of ['平底是什么意思？', '为什么要晾干', '这两条说的一样吗', '能不能只写三步', 'which one is faster']) expect(asksBack(q), q).toBe(true);
  for (const q of ['只要折法', '我觉得先晾干更要紧', '别写贵的纸', '写短一点', '补一句：我用的是报纸']) expect(asksBack(q), q).toBe(false);
});
