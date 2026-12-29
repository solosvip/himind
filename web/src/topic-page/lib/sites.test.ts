// 查证翻过的网页归成几处（第 11 张知识库工单）：左边的来源、那束线都照它认。
import { expect, test } from 'vitest';
import type { Check, Claim } from '../../bridge';
import { sitesOf } from './sites';

const seen = (url: string, name: string | null = null, role: Check['role'] = null): Check => ({ url, says: '编的', quote: null, on: '2026-12-28', role, name });
const claim = (id: string, ...checked: Check[]): Claim => ({ id, checked }) as unknown as Claim;

test('同一页的、名字一样的算一处，出处和第三方分开（防：同一页列两回，或者两种混成一处）', () => {
  const claims = [
    claim('s1', seen('https://www.example.org/manual/', '冲煮手册', 'origin'), seen('https://example.org/forum/1', '咖啡论坛', 'third')),
    claim('s2', seen('http://example.org/manual#heat', '说明书', 'origin')),
    claim('s3', seen('https://example.org/forum/2', '咖啡论坛', 'third'), seen('https://example.org/shop', '咖啡论坛', 'origin')),
    claim('s4'),
  ];
  const sites = sitesOf(claims);
  expect(sites.all.map(({ name, role, urls }) => [name, role, urls])).toEqual([
    ['冲煮手册', 'origin', ['https://www.example.org/manual/', 'http://example.org/manual#heat']],
    ['咖啡论坛', 'third', ['https://example.org/forum/1', 'https://example.org/forum/2']],
    ['咖啡论坛', 'origin', ['https://example.org/shop']],
  ]);
  const [manual, forum, shop] = sites.all.map((site) => site.key);
  expect(claims.map((one) => sites.of(one))).toEqual([[manual, forum], [manual], [forum, shop], []]);
  expect(sites.of(undefined)).toEqual([]);
});

test('以前查的没记名字和哪种：照网站合成一处，不混进出处、第三方（防：老的页左边空着，或者被当成出处）', () => {
  const old = claim('s1', seen('https://www.example.org/a'), seen('https://example.org/b'));
  const sites = sitesOf([old, claim('s2', seen('https://example.org/a', '某某手册', 'origin'))]);
  expect(sites.all.map(({ name, role, urls }) => [name, role, urls.length])).toEqual([
    ['example.org', null, 2],
    ['某某手册', 'origin', 1],
  ]);
});

test('用到的句子多的排前面，一样多的照先后；括号里的说明不列，去掉以后一样的算一处（防：先收着的正好是最常用的；同一家挨着列三回）', () => {
  const sites = sitesOf([
    claim('s1', seen('https://example.org/a', '冲煮协会', 'third'), seen('https://example.org/b', '咖啡论坛（说的是深烘，不是浅烘）', 'third')),
    claim('s2', seen('https://example.org/c', '咖啡论坛', 'third'), seen('https://example.org/d', '说明书 (2024 版)', 'origin')),
    claim('s3', seen('https://example.org/e', '（没写名字）', 'origin')),
  ]);
  expect(sites.all.map(({ name, urls }) => [name, urls.length])).toEqual([['咖啡论坛', 2], ['冲煮协会', 1], ['说明书', 1], ['（没写名字）', 1]]);
});

test('同一句给了两份（树上的、这条收藏里的），翻过的几处并在一起（防：后一份把前一份盖掉，点了那句少亮几处）', () => {
  const book = seen('https://example.org/a', '冲煮手册', 'origin'), forum = seen('https://example.org/b', '咖啡论坛', 'third');
  const sites = sitesOf([claim('s1', book), claim('s1', forum, book)]);
  expect(sites.all.map((one) => one.name)).toEqual(['冲煮手册', '咖啡论坛']);
  expect(sites.of({ id: 's1' })).toEqual(sites.all.map((one) => one.key));
});
