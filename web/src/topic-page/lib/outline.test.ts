// 目录列哪几节：和页上的节题一样多、一个先后。
import { expect, test } from 'vitest';
import type { Topic } from '../../bridge';
import { outlineOf } from './outline';
import { planTopic } from './plan';

const support = { entry: 'e1', title: '一份条目', item: 'x/1', claim: 'c1', removed: false };
const claim = (id: string, more: object = {}) => ({ id, facet: 'f1', mark: 'single', unused: null, text: id, supports: [support], ...more });
const topic = (more: object) =>
  ({
    facets: [{ id: 'k1', name: '要点' }, { id: 'f1', name: '磨豆' }, { id: 'v1', name: '有争议' }],
    claims: [claim('s1')], paragraphs: [], sources: [{ key: 'x/1' }], gaps: [], related: [], history: [], written: true, ...more,
  }) as unknown as Topic;
const names = (one: Topic) => outlineOf(one, planTopic(one)).map((head) => head.name);

test('正文几节照页上的先后，后面跟着待补充、相关主题这些；要点没有节题，不列（防：点目录里一行，页上没有这一节）', () => {
  const paragraph = (id: string, facet: string | null, text: string) => ({ id, facet, by: 'ai', text, stale: null });
  const whole = topic({
    claims: [claim('s1'), claim('s2', { unused: '和题目关系不大' })],
    paragraphs: [
      paragraph('p1', 'v1', '**水要多烫**（没有定论）\n\n- **刚烧开**｜甲\n- **九十六度**｜乙'),
      paragraph('p2', 'k1', '- **15 克**｜一次的豆子[^s1]'),
      paragraph('p3', 'f1', '先磨细[^s1]。'),
      paragraph('p4', null, '自己记一笔。'),
    ],
    gaps: [{ id: 'g1' }], related: [{}], history: [{}],
  });
  expect(names(whole)).toEqual(['磨豆', '有争议', '未写入正文', '待补充', '相关主题', '知识库里的相关条目', '更新记录']);
});

test('还没写成正文的：列说法和相关收藏；没有的不列', () => {
  expect(names(topic({ written: false }))).toEqual(['说法', '相关收藏', '知识库里的相关条目']);
  expect(names(topic({ claims: [claim('s1', { supports: [{ ...support, removed: true }] })] }))).toEqual(['说法']);
});
