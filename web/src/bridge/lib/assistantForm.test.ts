// 助手摆出来的一屏：后台给的四种块都读得懂，坏了一块只丢那一块；选了什么那几行带得出「按推荐」。
import { expect, test } from 'vitest';
import { parseChosen, parseForm } from './assistantForm';

const ref = { key: 'x/1', kind: 'item', title: '纸船怎么折', id: 1, author: '编的画师', source: 'x' };
const look = { kind: 'choices', id: 'look', title: '看中它什么', choices: [{ id: 'fold', text: '折法', suggested: true }, { id: 'paper', text: '用纸', note: '三种' }] };
const items = { kind: 'items', id: 'with', title: '一起写进来的收藏', items: [{ id: 'a', ref, relation: 'against', note: '说的相反', on: true }] };
const table = { kind: 'table', id: 'mind', title: '更在意哪几样', head: '折法', columns: [{ id: 'quick', text: '快' }], rows: [{ name: '平底', cells: ['三步'] }] };
const page = { kind: 'page', id: 'page', title: '写进', pages: [{ id: 'new', title: '纸船', note: '新的一页' }] };
const kinds = (raw: unknown) => parseForm(raw)?.blocks.map((one) => one.kind) ?? null;

test('四种块都读得懂：没写推荐的当没推荐，没写说明的是空', () => {
  const form = parseForm({ id: 7, send: '写成一页', blocks: [look, items, table, page] })!;
  expect(form).toMatchObject({ id: 7, send: '写成一页' });
  expect(form.blocks.map((one) => one.kind)).toEqual(['choices', 'items', 'table', 'page']);
  expect(form.blocks[0]).toMatchObject({ choices: [{ id: 'fold', note: null, suggested: true }, { id: 'paper', note: '三种', suggested: false }] });
  expect(form.blocks[1]).toMatchObject({ items: [{ id: 'a', relation: 'against', on: true, ref: { key: 'x/1' } }] });
});

test('坏了一块只丢那一块，一块都不剩的当没有（防：多了一种新的块，整屏打不开；或者摆出一屏空的）', () => {
  const broken = [
    { ...look, choices: [] }, { ...items, items: [{ id: 'a', ref, relation: 'cousin', on: true }] },
    { ...table, rows: [{ name: '平底', cells: ['三步', '半天'] }] }, { kind: 'slider', id: 's', title: '几步' }, null,
  ];
  for (const one of broken) expect(kinds({ id: 7, blocks: [one, page] }), JSON.stringify(one)).toEqual(['page']);
  expect([kinds({ id: 7, blocks: broken }), kinds({ blocks: [page] }), kinds(null)]).toEqual([null, null, null]);
});

test('选了什么：照推荐写的带着记号，自己点的不带，一样都没写的不算一行', () => {
  expect(parseChosen({ title: '看中', texts: ['折法'], advised: true })).toEqual({ title: '看中', texts: ['折法'], advised: true });
  expect(parseChosen({ title: '看中', texts: ['折法'], advised: false })).toEqual({ title: '看中', texts: ['折法'] });
  expect([parseChosen({ title: '看中', texts: [] }), parseChosen({ texts: ['折法'] })]).toEqual([null, null]);
});
