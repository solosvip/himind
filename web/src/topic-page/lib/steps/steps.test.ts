// 按存入顺序看（第 14 张知识库工单）：每一步有哪几条收藏、这一步带来了什么、那时该标什么，都照「哪条收藏撑着哪一句」现算。
import { describe, expect, test } from 'vitest';
import type { Check, Claim, SourceItem, Support, Topic } from '../../../bridge';
import { lookOf, stepAt, stepsOf, type Fresh, type Step } from './steps';

const item = (key: string, author: string) => ({ key, author }) as unknown as SourceItem;
const by = (key: string, relation: Support['relation'] = 'same', more: Partial<Support> = {}) =>
  ({ item: key, relation, from: 'author', who: null, fault: null, removed: null, ...more }) as unknown as Support;
const seen = { url: 'https://example.org/a', says: '编的', quote: null, on: '2026-12-28', role: 'origin', name: '冲煮手册' } as Check;
const claim = (id: string, mark: Claim['mark'], supports: Support[], more: Partial<Claim> = {}) =>
  ({ id, facet: 'f1', kind: '事实', mark, text: `编的说法 ${id}`, supports, checked: [], editedFields: [], unused: null, was: [], ...more }) as unknown as Claim;

const [甲, 乙, 丙] = [item('x/1', '甲'), item('x/2', '乙'), item('x/3', '丙')];
const topicOf = (claims: Claim[], more: Partial<Topic> = {}) =>
  ({
    id: 'n1', name: '手冲', line: '一句总结', written: true, sources: [甲, 乙, 丙], voices: 3, claims,
    past: [], timeline: [], aliases: [], paragraphs: [], facets: [], uses: [{}],
    gaps: [{ id: 'g1', text: '还缺一样', why: '' }], related: [{}], history: [{}], editedFields: ['name'], trouble: '上回没写成', ...more,
  }) as unknown as Topic;
/** 走到第几步：这一步动到的、页上有的几句各标什么 */
function walked(topic: Topic, steps: readonly Step[] = stepsOf(topic)) {
  return steps.map((_, i) => {
    const { fresh, topic: page } = stepAt(topic, steps, i + 1);
    return { fresh: Object.fromEntries(fresh), marks: Object.fromEntries(page.claims.map((one) => [one.id, one.mark])) };
  });
}
const freshOf = (topic: Topic) => walked(topic).map((one) => one.fresh);

describe('一步一步是哪几步', () => {
  test('一条收藏一步，照存入先后；查过的最后多一步查证（防：少一步，或者没查过也写着查证）', () => {
    const claims = [claim('s1', 'single', [by('x/1')]), claim('s2', 'single', [by('x/3')]), claim('s3', 'single', [by('x/2')])];
    expect(stepsOf(topicOf(claims))).toEqual([甲, 乙, 丙]);
    expect(stepsOf(topicOf([...claims, claim('s4', 'confirmed', [by('x/1')], { checked: [seen] })]))).toEqual([甲, 乙, 丙, null]);
  });

  test('不到两条收藏、还没写成正文的不分步（防：只有一条收藏也摆出一排按钮）', () => {
    const one = [claim('s1', 'confirmed', [by('x/1')], { checked: [seen] })], two = [...one, claim('s2', 'single', [by('x/2')])];
    expect(stepsOf(topicOf(one))).toEqual([]);
    expect(stepsOf(topicOf(two, { written: false }))).toEqual([]);
    expect(stepsOf(topicOf(two))).toHaveLength(3);
  });

  test('移出知识库的那条收藏不算一步，它说过的话也不算（防：移出去的还占着一步，点开是空的）', () => {
    const gone = by('x/2', 'same', { removed: true });
    const topic = topicOf([claim('s1', 'single', [by('x/1'), gone]), claim('s2', 'single', [gone]), claim('s3', 'single', [by('x/3')])]);
    expect(stepsOf(topic)).toEqual([甲, 丙]);
    expect(freshOf(topic)).toEqual([{ s1: 'new' }, { s3: 'new' }]);
  });
});

describe('这一步带来了什么', () => {
  const topic = topicOf([
    claim('两处都说', 'confirmed', [by('x/1'), by('x/2')], { checked: [seen] }),
    claim('只有乙说', 'single', [by('x/2')]),
    claim('丙说相反', 'disputed', [by('x/1'), by('x/3', 'against')], { checked: [seen] }),
    claim('丙的看法', 'opinion', [by('x/3')]),
    claim('丙说错了', 'confirmed', [by('x/3', 'same', { fault: 'wrong' })], { checked: [seen] }),
    claim('查证补的', 'confirmed', [], { checked: [seen] }),
  ]);

  test('头一回有的是新增，早有的又说到是重合，说法对不上是有争议；查证改正、补充、证实（防：右边的数和页上垫了底色的对不上）', () => {
    expect(freshOf(topic)).toEqual([
      { 两处都说: 'new', 丙说相反: 'new' },
      { 两处都说: 'again', 只有乙说: 'new' },
      { 丙说相反: 'clash', 丙的看法: 'new', 丙说错了: 'new' },
      { 两处都说: 'proved', 丙说相反: 'clash', 丙说错了: 'fixed', 查证补的: 'added' },
    ]);
  });

  test('那时该标什么：一个人说的先写单一来源，第二个人说了才算证实，有人说相反才算有争议（防：第一步就写着已证实）', () => {
    expect(walked(topic).map((one) => one.marks)).toEqual([
      { 两处都说: 'single', 丙说相反: 'single' },
      { 两处都说: 'confirmed', 只有乙说: 'single', 丙说相反: 'single' },
      { 两处都说: 'confirmed', 只有乙说: 'single', 丙说相反: 'disputed', 丙的看法: 'opinion', 丙说错了: 'single' },
      Object.fromEntries(topic.claims.map((one) => [one.id, one.mark])),
    ]);
  });

  test('还没来的不在页上：左边只有走到这一步的收藏和人数，总结、相关资源、待补充、更新记录最后才出来（防：第一步就看得到后面的话）', () => {
    const steps = stepsOf(topic), page = (n: number) => stepAt(topic, steps, n).topic;
    expect([1, 2, 3].map((n) => [page(n).sources.length, page(n).voices])).toEqual([[1, 1], [2, 2], [3, 3]]);
    expect(page(1).claims.map((one) => one.supports.map((held) => held.item))).toEqual([['x/1'], ['x/1']]);
    expect(page(3).claims.flatMap((one) => one.checked)).toEqual([]);
    const early = page(3), whole = page(4);
    expect([early.line, early.uses, early.gaps, early.related, early.history, early.trouble]).toEqual([null, [], [], [], [], null]);
    expect([whole.line, whole.uses, whole.gaps, whole.history, whole.claims]).toEqual([topic.line, topic.uses, topic.gaps, topic.history, topic.claims]);
  });

  test('前几步要剪字，最后一步都到齐了、一个字不剪（防：整页看着少了一句）', () => {
    const steps = stepsOf(topic);
    expect(stepAt(topic, steps, 3).trim).toBeTypeOf('function');
    expect(stepAt(topic, steps, 4).trim).toBeUndefined();
  });
});

describe('算几个人说的', () => {
  const marksAt2 = (...supports: Support[]) => {
    // 第三条另有一句，免得走到第二步就是最后一步
    const topic = topicOf([claim('s1', 'confirmed', supports), claim('s2', 'single', [by('x/3')])], { sources: [甲, item('x/2', '@甲'), 丙] });
    return walked(topic)[1]!.marks.s1;
  };

  test('同一个人的两条收藏还是一个人说的（防：一个人发两遍就写成已证实）', () => {
    expect(marksAt2(by('x/1'), by('x/2'))).toBe('single');
  });

  test('转述的算他转的那一位；没写是谁的，一条算一处', () => {
    expect(marksAt2(by('x/1'), by('x/2', 'same', { from: 'relayed', who: '丁' }))).toBe('confirmed');
    expect(marksAt2(by('x/1', 'same', { from: 'relayed', who: '丁' }), by('x/2', 'same', { from: 'relayed', who: '丁' }))).toBe('single');
    const claims = [claim('s1', 'confirmed', [by('x/1'), by('x/2')]), claim('s2', 'single', [by('x/3')])];
    const nameless = topicOf(claims, { sources: [item('x/1', ''), item('x/2', ''), 丙] });
    expect(walked(nameless)[1]!.marks.s1).toBe('confirmed');
  });
});

test('一开始就说相反的，等到有人说正面的那一步算有争议，不算新增，隔几步都一样（防：先存的那条反对的意见，被写成新增）', () => {
  const opposed = (then: string) => [by('x/1', 'against'), by(then)];
  const topic = topicOf([claim('隔一步', 'disputed', opposed('x/2')), claim('隔两步', 'disputed', opposed('x/3'))]);
  expect(freshOf(topic)).toEqual([{}, { 隔一步: 'clash' }, { 隔两步: 'clash' }]);
  expect(walked(topic).map((one) => one.marks)).toEqual([{}, { 隔一步: 'disputed' }, { 隔一步: 'disputed', 隔两步: 'disputed' }]);
});

test('换掉了的一句，到换掉它的那条收藏来以前还在页上，那一步写「更新」（防：看第一步就写着后来才有的说法，或者那一步空着）', () => {
  const old = (id: string, over: string, became: string | null, support: Support) =>
    ({ id, facet: 'f1', label: null, text: `编的说法 ${id}`, short: null, mark: 'single', state: 'changed',
      until: null, why: '', became, over, support, day: null });
  const claims = [claim('94 度', 'single', [by('x/2'), by('x/1', 'adds')], { was: ['92 度'] }), claim('磨细', 'single', [by('x/3')])];
  const topic = topicOf(claims, { past: [old('92 度', 'x/2', '94 度', by('x/1')), old('要电子秤', 'x/3', null, by('x/2'))] as unknown as Topic['past'] });
  expect(freshOf(topicOf([claim('95 度', 'single', [by('x/3')], { was: ['94 度', '92 度'] })], {
    past: [old('94 度', 'x/3', '95 度', by('x/2')), old('92 度', 'x/2', '94 度', by('x/1'))] as unknown as Topic['past'],
  }))).toEqual([{ '92 度': 'new' }, { '94 度': 'turned' }, { '95 度': 'turned' }]);
  expect(walked(topic)).toEqual([
    { fresh: { '92 度': 'new' }, marks: { '92 度': 'single' } },
    { fresh: { '94 度': 'turned', 要电子秤: 'new' }, marks: { '94 度': 'single', 要电子秤: 'single' } },
    { fresh: { 磨细: 'new' }, marks: { '94 度': 'single', 磨细: 'single' } },
  ]);
});

test('用户自己改过标记的，每一步都照他改的写（防：分步看时把用户改的字又变回去）', () => {
  const topic = topicOf([claim('s1', 'confirmed', [by('x/1')], { editedFields: ['mark'] }), claim('s2', 'single', [by('x/2')])]);
  expect(walked(topic).map((one) => one.marks.s1)).toEqual(['confirmed', 'confirmed']);
});

test('一处挂着几句：画最要紧的那种，对不上的先画红的；没动到的、看着整页时不画', () => {
  const fresh = new Map<string, Fresh>([['s1', 'again'], ['s2', 'clash'], ['s3', 'new'], ['s4', 'proved']]);
  expect([['s1', 's2'], ['s1', 's3'], ['s4', 's1'], ['s1'], ['s9']].map((ids) => lookOf(ids, fresh))).toEqual(['clash', 'new', 'proved', 'again', undefined]);
  expect(lookOf(['s1'], null)).toBeUndefined();
});
