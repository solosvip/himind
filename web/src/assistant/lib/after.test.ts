import { expect, test } from 'vitest';
import type { AssistantDeed, AssistantLine, AssistantRef } from '../../bridge';
import { afterwards, type AfterInput } from './after';

const ref = (key: string): AssistantRef => ({ key, kind: 'item', title: key, id: 1, author: null, source: 'x' });
const line = (answer: string, over: Partial<AssistantLine> = {}): AssistantLine => ({
  id: 1, said: '是哪条', askedAt: new Date(0), state: 'done', answer, problem: null, quote: null, doing: null, refs: [ref('x/1'), ref('x/2')], undo: null, ...over,
});
const still: AfterInput = { moved: false, typing: false, here: () => false };
const one = line('就是这条[[x/1|漂出港口]]。');

test('只指着一条：打开它，标那句原话，框收着；话长的框也展开', () => {
  expect(afterwards(one, still)).toEqual({ open: { ref: ref('x/1'), quote: '漂出港口' }, show: false });
  expect(afterwards(line(`${'很长的一段话'.repeat(20)}[[x/1]]`), still)).toMatchObject({ open: { ref: ref('x/1') }, show: true });
});

test('只有话、指着几条、说的就是正开着的这条、没答成：不换页，框展开', () => {
  for (const said of [line('没有讲过这个。'), line('两条[[x/1]]，还有[[x/2]]'), line('', { state: 'failed', problem: '余额不足' })]) {
    expect(afterwards(said, still)).toEqual({ open: null, show: true });
  }
  expect(afterwards(one, { ...still, here: () => true })).toEqual({ open: null, show: true });
});

test('走开了、正打着字、自己按了停下：什么都不动（防：看着别的，页面自己跳走）', () => {
  const gone = afterwards(one, { ...still, moved: true }), typing = afterwards(one, { ...still, typing: true });
  for (const after of [gone, typing, afterwards({ ...one, state: 'stopped' }, still)]) {
    expect(after).toEqual({ open: null, show: false });
  }
});

test('改了他正看着的那一份：框收着，不展开挡着它（防：改一段，说过的话整块弹上来盖住刚改的那段）', () => {
  const fixed = line('改好了这一段。[[x/1]]', { undo: 'can' });
  expect(afterwards(fixed, { ...still, here: () => true })).toEqual({ open: null, show: false });
  expect(afterwards(line('原文里就是这样写的：两回。[[x/1]]'), { ...still, here: () => true }).show, '没改的，为什么要看得到').toBe(true);
});

test('照标注改的：人就在那一批上，都改好了框收着、哪儿都不去；有没改成的展开，看它怎么说', () => {
  const edit = { id: 7, kind: 'sort' as const, title: '整理尚未归类的', state: 'done' as const, said: null, beganAt: new Date(0), undone: 0, unsure: 0 };
  const notes = [1, 2].map((row) => ({ row, title: '纸船', text: '放影像' }));
  const redone = (done: number) => line('已照标注改好。[[x/1]]', { undo: 'can', notes, edit: { ...edit, done } });
  expect([redone(2), redone(1), line('没有看懂。', { notes })].map((one) => afterwards(one, still))).toEqual([
    { open: null, show: false }, { open: null, show: true }, { open: null, show: true },
  ]);
});

test('改了好几条收藏：换到那一批，框收着；只改一条、已经停在那一批、走开了的不换（防：标一颗星，整页跳走）', () => {
  const batch = { id: 7, kind: 'change' as const, title: '标星', state: 'done' as const, said: null, beganAt: new Date(0), undone: 0 };
  const edit = (done: number, unsure = 0) => ({ ...batch, done, unsure });
  const changed = (count: number, over: Partial<AssistantLine> = {}) => line('标好了。[[x/1]]', { undo: 'can', edit: edit(count), ...over });
  expect(afterwards(changed(4), still)).toEqual({ open: { ref: expect.objectContaining({ key: 'b7', kind: 'edit', id: 7 }), quote: undefined }, show: false });
  expect(afterwards(changed(4), { ...still, here: ({ kind }) => kind === 'edit' })).toEqual({ open: null, show: false });
  expect(afterwards(changed(4), { ...still, moved: true })).toEqual({ open: null, show: false });
  expect(afterwards(changed(1), still).open?.ref.key, '只改了一条：去看那一条').toBe('x/1');
  const sheet = { ...still, onBatch: true };
  expect(afterwards(changed(1), sheet), '正在单子上一处处看：留在单子上').toEqual({ open: null, show: false });
  expect(afterwards(one, sheet).open?.ref.key, '没改东西、只问是哪条的照旧去').toBe('x/1');
  expect(afterwards(line('都拿不准。', { edit: edit(0, 6) }), still).open?.ref.key, '一条都没放进去，拿不准的等他点').toBe('b7');
});

test('只改了知识库里的一处：去那一页那一句；已经走到那儿的不再走（防：改完一句，先看一页只有一行的单子）', () => {
  const at = { topic: 'n1', claim: 's1' }, one = { id: 7, kind: 'change' as const, title: '修改「手冲咖啡」', said: null, state: 'done' as const };
  const fixed = line('已照原文改好。[[x/1]]', { undo: 'can', edit: { ...one, beganAt: new Date(0), done: 1, undone: 0, unsure: 0, at } });
  expect(afterwards(fixed, still)).toEqual({ open: { ref: expect.objectContaining({ key: 'b7', kind: 'edit', at }), quote: undefined }, show: false });
  expect(afterwards(fixed, { ...still, here: ({ kind }) => kind === 'edit' })).toEqual({ open: null, show: false });
  expect(afterwards(fixed, { ...still, moved: true })).toEqual({ open: null, show: false });
});

test('替他点的：等他点的、没做成的展开；做好了的收着，不去它提到的那一条；带他去了的也收着（防：要他点的那颗按钮收在里面看不见）', () => {
  const deed = (state: AssistantDeed['state'], over: Partial<AssistantDeed> = {}): AssistantDeed =>
    ({ id: 1, title: '导出', detail: null, state, problem: null, undoable: false, ...over });
  const after = (deeds: AssistantDeed[], answer = '好了。[[x/1]]') => afterwards(line(answer, { deeds }), still), long = '很长的一段话'.repeat(20);
  const these = [[deed('waiting')], [deed('failed')], [deed('done'), deed('waiting')]];
  expect(these.map((deeds) => after(deeds))).toEqual(Array(3).fill({ open: null, show: true }));
  expect(after([deed('done')])).toEqual({ open: null, show: false });
  expect(after([deed('done')], long).show, '话长的要看得到').toBe(true);
  const went = deed('done', { going: { how: 'here', page: { source: '设置', path: ['备份'] } } });
  expect(after([went], long), '人已经在那一页上了，不展开挡着').toEqual({ open: null, show: false });
  expect(afterwards(line('备好了。', { deeds: [deed('waiting')] }), { ...still, moved: true }), '走开了的不拽').toEqual({ open: null, show: false });
});

test('摆出一屏来问的展开给他看；照他点的写好一页：收起框、打开那一页，人已经在那一页就不换（防：一屏摆好了他看不到，或者写好了框还盖在页上）', () => {
  const topic: AssistantRef = { key: 'n1', kind: 'topic', title: '纸船', id: null, author: null, source: null };
  const form = { id: 7, send: '写', rest: '按推荐写', blocks: [] }, chosen = [{ title: '看中', texts: ['折法'] }];
  const made = line('写好了：三件事。[[n1]]', { chosen, refs: [topic], undo: 'can' });
  expect(afterwards(line('找到 3 条有关的。', { form }), still)).toEqual({ open: null, show: true });
  expect(afterwards(made, still)).toMatchObject({ open: { ref: topic }, show: false, fold: true });
  expect(afterwards(made, { ...still, here: () => true })).toEqual({ open: null, show: false, fold: true });
  expect(afterwards(made, { ...still, moved: true }).open, '走开了就不拉他回来').toBeNull();
  expect(afterwards({ ...made, state: 'failed', answer: '', problem: '余额不足', undo: null }, still), '没写成的照别的没答成的一样').toMatchObject({ show: true });
});
