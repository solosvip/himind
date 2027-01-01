// 目录列哪几节：和页上的节题一样多、一个先后。
import { expect, test } from 'vitest';
import type { Topic } from '../../bridge';
import { outlineOf } from './outline';
import { planTopic } from './plan';

const support = { entry: 'e1', title: '一份条目', item: 'x/1', claim: 'c1', removed: false };
const claim = (id: string, more: object = {}) => ({ id, facet: 'f1', mark: 'single', unused: null, text: id, supports: [support], was: [], ...more });
const topic = (more: object) =>
  ({
    facets: [{ id: 'k1', name: '要点' }, { id: 'f1', name: '磨豆' }, { id: 'v1', name: '有争议' }],
    claims: [claim('s1')], paragraphs: [], past: [], timeline: [], uses: [], sources: [{ key: 'x/1' }],
    gaps: [], related: [], together: [], history: [], written: true, ...more,
  }) as unknown as Topic;
const names = (one: Topic) => outlineOf(one, planTopic(one)).map((head) => head.name);

test('正文几节照页上的先后，后面跟着时间线、相关资源这些；要点没有节题，不列（防：点目录里一行，页上没有这一节）', () => {
  const paragraph = (id: string, facet: string | null, text: string) => ({ id, facet, by: 'ai', text, stale: null });
  const whole = topic({
    claims: [claim('s1'), claim('s2', { unused: '和题目关系不大' })],
    paragraphs: [
      paragraph('p1', 'v1', '**水要多烫**（没有定论）\n\n- **刚烧开**｜甲\n- **九十六度**｜乙'),
      paragraph('p2', 'k1', '- **15 克**｜一次的豆子[^s1]'),
      paragraph('p3', 'f1', '先磨细[^s1]。'),
      paragraph('p4', null, '自己记一笔。'),
    ],
    timeline: [{ on: '2026-11-05', text: '换了磨豆机', claims: [], olds: [], who: [] }], uses: [{}], gaps: [{ id: 'g1' }], related: [{}],
    together: [{}], history: [{}],
  });
  expect(names(whole)).toEqual(['磨豆', '有争议', '未写入正文', '时间线', '相关资源', '待补充', '相关主题', '整理时的选择', '更新记录']);
});

test('还没写成正文的：列说法和相关收藏；没有的不列', () => {
  expect(names(topic({ written: false }))).toEqual(['说法', '相关收藏']);
  expect(names(topic({ written: false, uses: [{}] }))).toEqual(['说法', '相关收藏', '相关资源']);
});
