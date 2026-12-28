// 主题页排哪些东西（第 03、12 张知识库工单）：一面一节、正文里没提到的说法不丢、有误的单拎、没写进正文的带原因单列。
import { describe, expect, test } from 'vitest';
import type { Claim, Paragraph, Topic } from '../../bridge';
import { blockOf, chunkOf, heldIn, oneSource, planTopic, sectionOf, type TopicPlan } from './plan';

const claim = (id: string, facet: string, mark: Claim['mark'] = 'confirmed', unused: string | null = null): Claim =>
  ({ id, facet, mark, unused, text: `编的说法 ${id}` }) as unknown as Claim;
const paragraph = (id: string, facet: string | null, text: string, by: 'ai' | 'user' = 'ai'): Paragraph =>
  ({ id, facet, by, text, stale: null }) as unknown as Paragraph;
const facets = [{ id: 'f1', name: '磨豆' }, { id: 'f2', name: '水温' }, { id: 'k1', name: '要点' }, { id: 'v1', name: '有争议' }] as unknown as Topic['facets'];
const parts = (plan: TopicPlan) => plan.sections.flatMap((one) => one.parts);

test('正文提到的排进句子里，没提到的跟在它那一面最后一段后面（防：说法写进了库、页面上找不到）', () => {
  const plan = planTopic({
    facets,
    claims: [claim('s1', 'f1'), claim('s2', 'f1'), claim('s3', 'f2')],
    paragraphs: [paragraph('p1', 'f1', '先说这样[^s1]。'), paragraph('p3', 'f1', '自己记一笔。', 'user'), paragraph('p2', 'f2', '再说那样[^s3]。')],
  });
  expect(parts(plan).map((part) => part.more.map((one) => one.id))).toEqual([[], ['s2'], []]);
  expect(plan.loose).toEqual([]);
  expect(plan.sections.map((one) => [one.name, one.parts.length])).toEqual([['磨豆', 2], ['水温', 1]]);
  expect(plan.order).toEqual(['s1', 's2', 's3']);
  expect(plan.first).toBe('s1');
});

test('有误的单拎到开头，不再跟在段后面（防：错的话混在结论里）', () => {
  const plan = planTopic({ facets, claims: [claim('s1', 'f1'), claim('s2', 'f1', 'wrong')], paragraphs: [paragraph('p1', 'f1', '先说这样[^s1]。')] });
  expect(plan.wrong.map((one) => one.id)).toEqual(['s2']);
  expect(parts(plan)[0]!.more).toEqual([]);
  expect(plan.first).toBe('s2');
});

test('没写进正文的单列一组带原因；正文里引了的不算没写（防：同一句列两回）', () => {
  const plan = planTopic({
    facets,
    claims: [claim('s1', 'f1', 'confirmed', '其实写进去了'), claim('s2', 'f1', 'single', '和题目关系不大')],
    paragraphs: [paragraph('p1', 'f1', '先说这样[^s1]。')],
  });
  expect(plan.unused.map((one) => one.id)).toEqual(['s2']);
  expect(parts(plan)[0]!.more).toEqual([]);
});

test('还没写成正文：说法全列出来（防：新主题点开一片空白）', () => {
  const plan = planTopic({ facets, claims: [claim('s1', 'f1'), claim('s2', 'f2')], paragraphs: [] });
  expect(plan.loose.map((one) => one.id)).toEqual(['s1', 's2']);
  expect(plan.first).toBe('s1');
});

describe('「要点」和「有争议」', () => {
  const plan = planTopic({
    facets,
    claims: [claim('s1', 'f1'), claim('s2', 'f2')],
    paragraphs: [
      paragraph('p1', 'v1', '**水要多烫**（没有定论）[^s2]\n\n- **刚烧开**｜甲\n- **九十六度**｜乙'),
      paragraph('p2', 'f1', '先说这样[^s1]。'),
      paragraph('p3', 'f2', '再说那样[^s2]。'),
      paragraph('p4', 'k1', '- **15 克**｜一次的豆子[^s1]'),
    ],
  });

  test('要点提到最前、不写节题，有争议排到正文最后（防：开头看不到几个数，争议夹在结论中间）', () => {
    expect(plan.sections.map((one) => [one.use, one.name])).toEqual([['points', null], [null, '磨豆'], [null, '水温'], ['clashes', '有争议']]);
  });

  test('里头装着说法的，就是一面，照它的名字、照它的先后排（防：用户自己起名「有争议」的一面被挪到最后）', () => {
    const paragraphs = [paragraph('p1', 'v1', '**先看这个。** 编的[^s1]。'), paragraph('p2', 'f1', '再看那个[^s2]。')];
    const own = planTopic({ facets, claims: [claim('s1', 'v1'), claim('s2', 'f1')], paragraphs });
    expect(own.sections.map((one) => [one.use, one.name])).toEqual([[null, '有争议'], [null, '磨豆']]);
  });

  test('一打开先选正文里头一句，不选要点里的数', () => {
    const paragraphs = [paragraph('p1', 'f1', '先说[^s2]。'), paragraph('p2', 'k1', '- **15 克**｜豆子[^s1]')];
    expect(planTopic({ facets, claims: [claim('s1', 'f1'), claim('s2', 'f1')], paragraphs }).first).toBe('s2');
  });

  test('同一句在几处：点的是哪一处，依据就摆在哪一处；不知道是哪一处的先认正文（防：点了下面那一处，依据冒在上面）', () => {
    expect(blockOf(plan, { claim: 's2', spot: 'p1.0' })).toBe('p1');
    expect(blockOf(plan, { claim: 's2', spot: 'p3.0.0.0' })).toBe('p3');
    expect(blockOf(plan, { claim: 's1', spot: null })).toBe('p2');
    // 原来那一处已经改没了
    expect(blockOf(plan, { claim: 's1', spot: 'p9.0' })).toBe('p2');
    expect([sectionOf(plan, { claim: 's2', spot: 'p1.0' }), sectionOf(plan, { claim: 's2', spot: null })]).toEqual(['v1', 'f2']);
  });

  test('窄窗口里依据摆在点中的那一块下面，不摆到整段最后（防：一节有表有清单，点了表里一行，依据远在一屏以外）', () => {
    const long = planTopic({
      facets,
      claims: [claim('s1', 'f1'), claim('s2', 'f1'), claim('s3', 'f1')],
      paragraphs: [paragraph('p1', 'f1', '先说这样[^s1]。\n\n- 甲[^s2]\n- 乙\n\n再说一遍[^s1]。')],
    }).sections[0]!.parts[0]!;
    expect(chunkOf(long, { claim: 's2', spot: 'p1.1.0.0' })).toBe(1);
    expect([chunkOf(long, { claim: 's1', spot: 'p1.2.0.0' }), chunkOf(long, { claim: 's1', spot: null })]).toEqual([2, 0]);
    // 补列在后面的那几句；原来那一块换成了别的话
    expect([chunkOf(long, { claim: 's3', spot: 'p1.more.0' }), chunkOf(long, { claim: 's2', spot: 'p1.0.0.0' })]).toEqual([3, 1]);
  });

  test('左边的线照每一节写到的句子牵：要点里写到的也算（防：要点那片叶子没有线牵过来）', () => {
    expect(plan.sections.map((one) => heldIn(plan, one).map((held) => held.id))).toEqual([['s1'], ['s1'], ['s2'], ['s2']]);
  });
});

test('有误的不在哪一节里：左边的线亮它自己那一面', () => {
  const plan = planTopic({ facets, claims: [claim('s1', 'f1'), claim('s2', 'f1', 'wrong')], paragraphs: [paragraph('p1', 'f1', '先说这样[^s1]。')] });
  expect([blockOf(plan, { claim: 's2', spot: null }), sectionOf(plan, { claim: 's2', spot: null })]).toEqual(['wrong', 'f1']);
  expect(heldIn(plan, plan.sections[0]!).map((one) => one.id)).toEqual(['s1', 's2']);
});

test('「仅一处来源」：收藏里只有一个人说过、上网也没查到别处才写（防：旁边写着「已证实 4」，页头还说只有一处）', () => {
  const seen = (url: string) => ({ url, says: '编的', quote: null, on: '2026-12-24', role: null, name: null });
  const said = (...checked: string[]) => ({ ...claim('s1', 'f1'), checked: checked.map(seen) });
  expect(oneSource({ voices: 1, claims: [said(), said()] })).toBe(true);
  expect(oneSource({ voices: 1, claims: [said(), said('https://example.org/a')] })).toBe(false);
  expect(oneSource({ voices: 2, claims: [said()] })).toBe(false);
});
