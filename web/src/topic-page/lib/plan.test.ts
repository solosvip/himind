// 主题页排哪些东西（第 03、12 张知识库工单）：一面一节、正文里没提到的说法不丢、有误的单拎、没写进正文的带原因单列。
import { describe, expect, test } from 'vitest';
import type { Claim, Paragraph, Topic } from '../../bridge';
import { basisOf, blockOf, briefOf, chunkOf, heldBy, heldIn, oneSource, planTopic, sectionOf, toldIn, type TopicPlan } from './plan';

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

test('用户自己添的一段和他改过的 AI 正文分得开：一个写「你写的」，一个写「已编辑」（防：他改了一个字，整段算成他写的）', () => {
  const fixed = { ...paragraph('p2', 'f1', '改过的一段。', 'user'), ai: { text: '原来的一段。' } };
  const plan = planTopic({ facets, claims: [], paragraphs: [paragraph('p1', 'f1', '自己记一笔。', 'user'), fixed, paragraph('p3', 'f1', '照旧的一段。')] });
  expect(parts(plan).map(({ by, own }) => [by, own])).toEqual([['user', true], ['user', false], ['ai', false]]);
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

describe('开头写了「结论」的一页', () => {
  const judged = [{ id: 'j1', name: '结论' }, { id: 'm1', name: '常见误解' }, ...facets] as unknown as Topic['facets'];
  const said = [claim('s1', 'f1'), claim('s2', 'f2'), claim('s3', 'f1', 'wrong'), claim('s4', 'f2', 'wrong')];
  const head = '| 情况 | 选择 | 代价 |\n| --- | --- | --- |\n';
  const plan = planTopic({
    facets: judged,
    claims: said,
    paragraphs: [
      paragraph('p1', 'f1', '**磨细一格**\n\n- **刻度**：第 14 格[^s1]'),
      paragraph('p2', 'v1', '**水要多烫**（没有定论）[^s2]\n\n- **刚烧开**｜甲\n- **九十六度**｜乙\n\n**闷多久**（算法不同）[^s1]\n\n- **一分钟**｜甲\n- **半分钟**｜乙'),
      paragraph('p3', 'm1', '- **越细越好**[^s3]：太细会苦[^s1]'),
      paragraph('p4', 'j1', `${head}| 三个人喝 | 大号 | 没人写过 |\n| 一个人喝 | 小号[^s2][^s1] | 冲两回 |`),
    ],
  });

  test('先结论、再常见误解，结论不写节题，有争议还在最后', () => {
    expect(plan.sections.map((one) => [one.use, one.name])).toEqual([['verdict', null], ['myths', '常见误解'], [null, '磨豆'], ['clashes', '有争议']]);
    expect([plan.judged, planTopic({ facets, claims: said, paragraphs: [] }).judged]).toEqual([true, false]);
  });

  test('一打开点着头一条有凭据的结论，旁边列它由哪几句得来；点了其中一句就不是整条了（防：打开先看到一句有误的，或者空着一栏）', () => {
    expect(plan.verdict).toEqual({ claim: 's2', spot: 'p4.0.1', whole: true });
    expect(basisOf(plan, plan.verdict!)?.map((one) => one.id)).toEqual(['s2', 's1']);
    expect(basisOf(plan, { claim: 's1', spot: 'p4.0.1' })).toBeNull();
    // 那一条后来改没了
    expect(basisOf(plan, { claim: 's2', spot: 'p4.0.7', whole: true })).toBeNull();
  });

  test('误解里讲到的有误不再单拎一遍，没讲到的照旧拎出来（防：同一句错话在开头出现两回，或者漏了一句）', () => {
    expect(plan.wrong.map((one) => one.id)).toEqual(['s4']);
  });

  test('不知道点的是哪一处的，先认下面的正文，不认开头几条', () => {
    expect([blockOf(plan, { claim: 's1', spot: null }), sectionOf(plan, { claim: 's1', spot: null })]).toEqual(['p1', 'f1']);
  });

  test('收成一行时写哪一句：段首加黑的，括号里的解释不写；几件争议写各自的题目；已经写在名字后面的，展开不写第二遍', () => {
    expect(plan.sections.map(briefOf).slice(2)).toEqual(['磨细一格', '水要多烫；闷多久']);
    const one = (text: string) => planTopic({ facets: judged, claims: said, paragraphs: [paragraph('p1', 'f1', text)] }).sections[0]!;
    expect(briefOf(one('**先磨细。**（刻度往小拧） 再提水温[^s1]。'))).toBe('先磨细');
    expect(briefOf(one('只有一句话[^s1]。'))).toBe('只有一句话');
    expect(briefOf(one('**都在 Kettle（卖壶的网站）上买**'))).toBe('都在 Kettle 上买');
    expect([toldIn(plan.sections[2]!), toldIn(one('**先磨细**（刻度往小拧）[^s1]。'))]).toEqual([0, -1]);
  });

  test('没什么可选的一页，「结论」是空的一面：没有开头那几条，正文照样一行一件事（防：每行后面不写是谁说的）', () => {
    const none = planTopic({ facets: judged, claims: said, paragraphs: [paragraph('p1', 'f1', '**磨细一格**\n\n- **刻度**：第 14 格[^s1]')] });
    expect([none.judged, none.verdict, none.sections.map((one) => one.name)]).toEqual([true, null, ['磨豆']]);
    expect(none.sections[0]!.parts[0]!.blocks.map((one) => one.kind)).toEqual(['p', 'pairs']);
  });

  test('用户拿「结论」这个名字叫自己的一面、里头装着说法：照平常的一节排', () => {
    const own = planTopic({ facets: judged, claims: [claim('s1', 'j1')], paragraphs: [paragraph('p1', 'j1', `${head}| 一个人喝 | 小号[^s1] | 冲两回 |`)] });
    expect([own.judged, own.verdict, own.sections[0]!.name]).toEqual([false, null, '结论']);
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

describe('一行一件事的几节', () => {
  const row = (id: string, facet: string, more: Partial<Claim> = {}) =>
    ({ ...claim(id, facet), row: true, label: null, short: null, was: [], ...more }) as Claim;
  const seen = (plan: TopicPlan) => plan.sections.map((one) => [one.name, one.parts.map((part) => part.id)]);

  test('排在自己那一节里，用户自己记的在它后面，有争议还在最后；不算没写进正文的（防：一节的几行跑到页尾，或者同一句列两回）', () => {
    const plan = planTopic({
      facets,
      claims: [row('s1', 'f1'), row('s2', 'f2', { unused: '编的原因' })],
      paragraphs: [paragraph('p1', 'v1', '**水要多烫**（没有定论）[^s2]\n\n- **刚烧开**｜甲\n- **九十六度**｜乙'), paragraph('p2', 'f1', '自己记一笔。', 'user')],
    });
    expect(seen(plan)).toEqual([['磨豆', ['r-f1', 'p2']], ['水温', ['r-f2']], ['有争议', ['p1']]]);
    expect([plan.loose, plan.unused, plan.order, plan.judged, plan.folded]).toEqual([[], [], ['s1', 's2'], true, false]);
  });

  test('老的页：排在 AI 写的那几段后面、自己记的前面；这一页还照老样子（防：新来的一句插到人家一段话中间）', () => {
    const plan = planTopic({
      facets, claims: [claim('s1', 'f1'), row('s2', 'f1')], paragraphs: [paragraph('p1', 'f1', '先说这样[^s1]。'), paragraph('p2', 'f1', '自己记一笔。', 'user')],
    });
    expect([seen(plan), plan.judged]).toEqual([[['磨豆', ['p1', 'r-f1', 'p2']]], false]);
  });

  test('「结论」引过的那句，自己那一节里照样有一行，从别处来先认那一行（防：下面少了一行，想改的时候找不到）', () => {
    const plan = planTopic({
      facets: [{ id: 'j1', name: '结论' }, ...facets] as unknown as Topic['facets'], claims: [row('s1', 'f1')],
      paragraphs: [paragraph('p1', 'j1', '| 情况 | 选择 | 代价 |\n| --- | --- | --- |\n| 一个人喝 | 小号[^s1] | 冲两回 |')],
    });
    expect([seen(plan), blockOf(plan, { claim: 's1', spot: null })]).toEqual([[[null, ['p1']], ['磨豆', ['r-f1']]], 'r-f1']);
  });

  test('没写结论、又有四十行以上：各节先收着，写后台给的那一句，没给的写有几句（防：一打开一百行，看不出这一页讲了什么）', () => {
    const rows = (many: number) => Array.from({ length: many }, (_, i) => row(`s${i}`, i ? 'f1' : 'f2'));
    const plan = planTopic({ facets: [{ ...facets[0]!, line: '大多第 14 格。' }, facets[1]!], claims: rows(40), paragraphs: [] });
    expect([plan.folded, plan.verdict, plan.sections.map(briefOf)]).toEqual([true, null, ['大多第 14 格', '1 句']]);
    expect(planTopic({ facets, claims: rows(39), paragraphs: [] }).folded).toBe(false);
  });

  test('不算数了的：跟着换成的那句走的、时间线上写着的不再列；剩下的留在自己那一节，整节都没了也留着节名（防：划掉的话哪儿都找不到，或者列两回）', () => {
    const past = ['s6', 's7', 's8', 's9'].map((id) => ({ id, facet: id === 's6' ? 'f2' : 'f1' })) as unknown as Topic['past'];
    const plan = planTopic({
      facets, past, claims: [row('s1', 'f1', { was: ['s8'] })], paragraphs: [],
      timeline: [{ on: '2026-11-05', published: false, text: '换了磨豆机', claims: [], olds: ['s7'], who: [], item: null }],
    });
    expect(plan.sections.map((one) => [one.name, one.gone.map((old) => old.id)])).toEqual([['磨豆', ['s9']], ['水温', ['s6']]]);
  });
});

test('几条收藏说到这一句：移出知识库的、说的是原来那句的不算（防：94 度后面写着两条，其中一条说的是 92 度）', () => {
  const support = (item: string, more: object = {}) => ({ item, removed: null, was: false, ...more });
  const said = (...supports: object[]) => ({ ...claim('s1', 'f1'), supports }) as unknown as Claim;
  expect([
    said(support('x/1'), support('x/2')), said(support('x/1'), support('x/2', { was: true })), said(support('x/1'), support('x/2', { removed: true })),
  ].map(heldBy)).toEqual([2, 1, 1]);
});
