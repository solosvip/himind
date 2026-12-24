import { describe, expect, it } from 'vitest';
import type { PlanStem } from './plan';
import { roomFor, titlesOf } from './titles';

const leaf = (id: string, name: string) => ({ key: id, target: { kind: 'topic', id }, name }) as PlanStem['leaves'][number];
const stem = (key: string, name: string, leaves: PlanStem['leaves'], single = false): PlanStem => ({
  key, target: { kind: 'node', id: key }, name, trunk: 0, branch: 0, single, leaves,
});
const plan = {
  trunks: [{ id: 'trunk', name: '主干' }],
  stems: [stem('b1', '分支一', [leaf('t1', '短题'), leaf('t2', '长一点的题目')]), stem('b2', '分支二', [leaf('t3', '别的')])],
};

describe('最近更新里树上写哪几个名字', () => {
  it('一根茎上只亮一个主题写主题名，亮几个写分支名，没亮的不写', () => {
    expect([...titlesOf(plan, [['t1']])]).toEqual([['b1', '短题']]);
    expect([...titlesOf(plan, [['t1'], ['t2']])]).toEqual([['b1', '分支一']]);
  });

  it('几回各写什么，照最长的留地方（防：换着点时名字挤到一起）', () => {
    expect(roomFor(plan, [[['t1']], [['t2']], [['t3']]])).toEqual(new Map([['b1', '长一点的题目'], ['b2', '别的']]));
  });
});
