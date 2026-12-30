import { expect, test } from 'vitest';
import type { Prompt } from '../../bridge';
import { bundled, inside, isBundle } from './bundles';

const SET = { url: 'https://example.com/set', collection: '二十四节气的画' };
const prompt = (id: number, over: Partial<Prompt> = {}): Prompt => ({
  id, kind: 'image', category: 1, filed: false, title: `第 ${id} 条`, line: null, text: '', foreign: false, chinese: null, translation: null, model: null,
  references: 0, slots: [], segments: [], media: [], item: id, source: 'x', author: '', handle: null, url: `https://example.com/${id}`,
  published: null, saved: new Date(0), starred: false, heard: null, collection: null, steps: [], trashed: null, ...over,
});
const told = (some: readonly Prompt[]) => bundled(some).map((one) => (isBundle(one) ? [one.name, inside(one).map(({ id }) => id)] : one.id));

test('一条收藏里的一长串收成一格，排在头一条那儿；别的照原来的先后', () => {
  expect(told([prompt(1), prompt(2, SET), prompt(3), prompt(4, SET), prompt(5, SET)])).toEqual([1, [SET.collection, [2, 4, 5]], 3]);
});

test('两条收藏起了一样的名字、一条里图片和视频各一长串：各收各的（防：两篇的混成一格）', () => {
  const other = { ...SET, url: 'https://example.com/other' }, film = { ...SET, kind: 'video' } as const;
  const some = [prompt(1, SET), prompt(2, other), prompt(3, SET), prompt(4, other), prompt(5, film), prompt(6, film)];
  expect(told(some).map((one) => (one as unknown[])[1])).toEqual([[1, 3], [2, 4], [5, 6]]);
});

test('自己放进一个分类的不收在里面；只剩一条的照平常画（防：放进「海报」了还躲在合集里；点开合集只有一条）', () => {
  const filed = prompt(2, { ...SET, filed: true });
  expect(told([prompt(1, SET), filed, prompt(3, SET)])).toEqual([[SET.collection, [1, 3]], 2]);
  expect(told([prompt(1, SET), filed])).toEqual([1, 2]);
});

test('文字的一条条摊着，不收（防：一篇里的二十几条收成一行，看不见里面写的什么）', () => {
  const some = [1, 2, 3].map((id) => prompt(id, { ...SET, kind: 'text' }));
  expect(told(some)).toEqual([1, 2, 3]);
});

test('重新要来一份、少了几条，还是同一个（防：正摊开着，删掉里面一条，它自己收了起来）', () => {
  const keyOf = (...ids: number[]) => bundled(ids.map((id) => prompt(id, SET))).map((one) => isBundle(one) && one.key);
  expect(keyOf(2, 3)).toEqual(keyOf(1, 2, 3));
});
