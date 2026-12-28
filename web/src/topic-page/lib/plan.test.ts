// 主题页排哪些东西（第 03 张知识库工单）：正文里没提到的说法不丢、有误的单拎、没写进正文的带原因单列。
import { expect, test } from 'vitest';
import type { Claim, Paragraph } from '../../bridge';
import { oneSource, planTopic } from './plan';

const claim = (id: string, facet: string, mark: Claim['mark'] = 'confirmed', unused: string | null = null): Claim =>
  ({ id, facet, mark, unused, text: `编的说法 ${id}` }) as unknown as Claim;
const paragraph = (id: string, facet: string | null, text: string, by: 'ai' | 'user' = 'ai'): Paragraph =>
  ({ id, facet, by, text, stale: null }) as unknown as Paragraph;

test('正文提到的排进句子里，没提到的跟在它那一面最后一段后面（防：说法写进了库、页面上找不到）', () => {
  const plan = planTopic({
    claims: [claim('s1', 'f1'), claim('s2', 'f1'), claim('s3', 'f2')],
    paragraphs: [paragraph('p1', 'f1', '先说这样[^s1]。'), paragraph('p2', 'f2', '再说那样[^s3]。'), paragraph('p3', 'f1', '自己记一笔。', 'user')],
  });
  expect(plan.parts.map((part) => part.more.map((one) => one.id))).toEqual([[], [], ['s2']]);
  expect(plan.loose).toEqual([]);
  expect(plan.parts.map((part) => part.facet)).toEqual(['f1', 'f2', null]);
  expect(plan.order).toEqual(['s1', 's3', 's2']);
  expect(plan.first).toBe('s1');
});

test('有误的单拎到开头，不再跟在段后面（防：错的话混在结论里）', () => {
  const plan = planTopic({
    claims: [claim('s1', 'f1'), claim('s2', 'f1', 'wrong')],
    paragraphs: [paragraph('p1', 'f1', '先说这样[^s1]。')],
  });
  expect(plan.wrong.map((one) => one.id)).toEqual(['s2']);
  expect(plan.parts[0]!.more).toEqual([]);
  expect(plan.first).toBe('s2');
});

test('没写进正文的单列一组带原因；正文里引了的不算没写（防：同一句列两回）', () => {
  const plan = planTopic({
    claims: [claim('s1', 'f1', 'confirmed', '其实写进去了'), claim('s2', 'f1', 'single', '和题目关系不大')],
    paragraphs: [paragraph('p1', 'f1', '先说这样[^s1]。')],
  });
  expect(plan.unused.map((one) => one.id)).toEqual(['s2']);
  expect(plan.parts[0]!.more).toEqual([]);
});

test('还没写成正文：说法全列出来（防：新主题点开一片空白）', () => {
  const plan = planTopic({ claims: [claim('s1', 'f1'), claim('s2', 'f2')], paragraphs: [] });
  expect(plan.loose.map((one) => one.id)).toEqual(['s1', 's2']);
  expect(plan.first).toBe('s1');
});

test('「仅一处来源」：收藏里只有一个人说过、上网也没查到别处才写（防：旁边写着「已证实 4」，页头还说只有一处）', () => {
  const seen = (url: string) => ({ url, says: '编的', quote: null, on: '2026-12-24', role: null, name: null });
  const said = (...checked: string[]) => ({ ...claim('s1', 'f1'), checked: checked.map(seen) });
  expect(oneSource({ voices: 1, claims: [said(), said()] })).toBe(true);
  expect(oneSource({ voices: 1, claims: [said(), said('https://example.org/a')] })).toBe(false);
  expect(oneSource({ voices: 2, claims: [said()] })).toBe(false);
});
