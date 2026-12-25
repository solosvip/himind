import { expect, test } from 'vitest';
import { alsoChanged, askedBy, mergedName } from './projectTags';

const project = (id: number) => ({ id, name: `made-up-${id}` });

test('谁提的：三个以内全写，再多写一共几个', () => {
  expect(askedBy({ id: 1, kind: 'tag', name: '台灯', projects: [project(1)] })).toBe('标签 · 来自 made-up-1');
  expect(askedBy({ id: 1, kind: 'category', name: '硬件', projects: [1, 2, 3, 4].map(project) })).toBe('分类 · 来自 made-up-1、made-up-2、made-up-3 等 4 个项目');
});

test('合并后默认叫用得最多的那个，一样多的取先选的；跟着变了几个，没有的不写', () => {
  const all = [{ name: '台灯', count: 2, note: null }, { name: '夜灯', count: 5, note: null }, { name: '落地灯', count: 5, note: null }];
  expect(mergedName(['台灯', '落地灯', '夜灯'], all)).toBe('落地灯');
  expect(mergedName([], all)).toBe('');
  expect([alsoChanged(3, '随之更改'), alsoChanged(0, '随之更改')]).toEqual(['，3 个项目随之更改', '']);
});
