// 知识库一页列哪些条目（第 1 段第 34 张工单）：全部、一个分类、一种条目类型；新收的在前，同一天的照后台给的先后。
import { expect, test } from 'vitest';
import type { Kb, KbEntry } from '../../bridge';
import { kbPage } from '../../nav';
import { entriesOf, typeIcon } from './kbList';

const entry = (id: number, dir: string, type: string, addedOn: string): KbEntry => ({ id, dir, type, addedOn, updatedOn: addedOn, title: `第 ${id} 条`, tags: [], source: null, abstract: '' });
const kb: Kb = {
  dirs: ['提示词', '工具与服务'],
  types: ['深度参考', '产品档案'],
  entries: [entry(1, '提示词', '深度参考', '2026-10-01'), entry(2, '工具与服务', '产品档案', '2026-10-18'), entry(3, '提示词', '产品档案', '2026-10-18')],
};
const ids = (list: KbEntry[]) => list.map((one) => one.id);

test('全部条目：新收的在前，同一天的照后台的先后（刚入库的排在前面）', () => {
  expect(ids(entriesOf(kb, kbPage()))).toEqual([2, 3, 1]);
});

test('一个分类、一种条目类型只列它的', () => {
  expect(ids(entriesOf(kb, kbPage(['分类', '提示词'])))).toEqual([3, 1]);
  expect(ids(entriesOf(kb, kbPage(['类型', '产品档案'])))).toEqual([2, 3]);
  expect(entriesOf(kb, kbPage(['分类', '没有的分类']))).toEqual([]);
});

test('还没要到知识库是空的；认不得的条目类型用文档图标', () => {
  expect(entriesOf(null, kbPage())).toEqual([]);
  expect(typeIcon('深度参考')).toBe('doc');
  expect(typeIcon('新的类型')).toBe('doc');
  expect(typeIcon('产品档案')).toBe('cloud');
});
