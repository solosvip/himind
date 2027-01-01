// 助手摆出来的一屏：后台给的五种块都读得懂，坏了一块只丢那一块；选了什么那几行带得出「按推荐」。
import { expect, test } from 'vitest';
import { linesOf, parseChosen, parseForm } from './assistantForm';

const ref = { key: 'x/1', kind: 'item', title: '纸船怎么折', id: 1, author: '编的画师', source: 'x' };
const why = { kind: 'labels', id: 'why', title: '为什么收', note: '多半想照着折', labels: [{ id: '2', text: '照着做', on: true }, { id: '3', text: '好工具' }] };
const use = {
  kind: 'choices', id: 'use', title: '以后做什么事用得上它',
  choices: [{ id: 'fold', text: '下雨天带孩子折一只', makes: '做法', note: '几步、用什么纸', suggested: true }, { id: 'none', text: '不用写', alone: '不写' }],
};
const items = { kind: 'items', id: 'with', title: '从收藏里补上的', items: [{ id: 'a', ref, relation: 'against', note: '说的相反', on: true, when: ['fold'] }] };
const gaps = { kind: 'gaps', id: 'gaps', title: '收藏里还缺的', gaps: [{ text: '多大的孩子折得动', when: ['fold'] }] };
const pages = { kind: 'pages', id: 'page', title: '写到知识树上', pages: [{ id: 'fold', title: '纸船', note: '新的一页' }] };
const kinds = (raw: unknown) => parseForm(raw)?.blocks.map((one) => one.kind) ?? null;

test('五种块都读得懂：没写推荐的当没推荐，没写说明的是空，没写哪一件才摆出来的一直在', () => {
  const form = parseForm({ id: 7, send: '写', rest: '按推荐写', blocks: [why, use, items, gaps, pages] })!;
  expect(form).toMatchObject({ id: 7, send: '写', rest: '按推荐写' });
  expect(form.blocks.map((one) => one.kind)).toEqual(['labels', 'choices', 'items', 'gaps', 'pages']);
  expect(form.blocks[0]).toEqual({ ...why, labels: [why.labels[0], { id: '3', text: '好工具', on: false }], others: [] });
  expect(form.blocks[1]).toMatchObject({ choices: [
    { id: 'fold', makes: '做法', note: '几步、用什么纸', suggested: true, alone: null }, { id: 'none', makes: null, note: null, suggested: false, alone: '不写' },
  ] });
  expect(form.blocks[2]).toMatchObject({ items: [{ id: 'a', relation: 'against', on: true, when: ['fold'], ref: { key: 'x/1' } }] });
  expect(form.blocks[4]).toMatchObject({ pages: [{ id: 'fold', when: [] }] });
});

test('坏了一块只丢那一块，一块都不剩的当没有（防：多了一种新的块，整屏打不开；或者摆出一屏空的）', () => {
  const broken = [
    { ...why, labels: [] }, { ...use, choices: [{ id: 'fold' }] }, { ...items, items: [{ id: 'a', ref, relation: 'cousin', on: true }] },
    { ...gaps, gaps: [{ when: [] }] }, { kind: 'slider', id: 's', title: '几步' }, null,
  ];
  for (const one of broken) expect(kinds({ id: 7, blocks: [one, pages] }), JSON.stringify(one)).toEqual(['pages']);
  expect([kinds({ id: 7, blocks: broken }), kinds({ blocks: [pages] }), kinds(null)]).toEqual([null, null, null]);
});

test('选了什么：照推荐写的带着记号，自己点的不带，一样都没写的不算一行', () => {
  expect(parseChosen({ title: '以后做什么事用得上它', texts: ['折一只'], advised: true })).toEqual({ title: '以后做什么事用得上它', texts: ['折一只'], advised: true });
  expect(parseChosen({ title: '分类', texts: ['手工'], advised: false })).toEqual({ title: '分类', texts: ['手工'] });
  expect([parseChosen({ title: '分类', texts: [] }), parseChosen({ texts: ['手工'] })]).toEqual([null, null]);
});

test('两三个字的几样排在一行，长的一行一个（防：「照着做」「长知识」各占一行，一回的选择拉得老长）', () => {
  expect(linesOf(['照着做', '长知识'])).toEqual(['照着做、长知识']);
  expect(linesOf(['照着做', '编的画师：纸船怎么折'])).toEqual(['照着做', '编的画师：纸船怎么折']);
  expect(linesOf([])).toEqual([]);
});
