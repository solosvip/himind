import { describe, expect, it } from 'vitest';
import { branch, tree } from '../knowledge/tree';
import { answerKnowledge } from './fakeKnowledge';

describe('假外框的知识树', () => {
  const answer = answerKnowledge('GET', '/v1/knowledge/tree')!;
  const read = tree(answer.body)!;

  it('和后台回的是同一个样子，页面读得懂', () => {
    expect(read).toBeDefined();
    expect(read.trunks).toHaveLength(4);
    expect(read.totals.topics).toBeGreaterThan(50);
  });

  it('数目对得上：每一处是底下加起来的，几组点合起来是全部', () => {
    const sum = (values: number[]) => values.reduce((a, b) => a + b, 0);
    for (const trunk of read.trunks) {
      expect(trunk.topics).toBe(sum(trunk.children.map((child) => child.topics)) + (trunk.topicList?.length ?? 0));
    }
    expect(sum(read.river.heaps.map((heap) => heap.items))).toBe(read.totals.items);
  });

  it('每次要都是同一棵', () => {
    expect(answerKnowledge('GET', '/v1/knowledge/tree')).toEqual(answer);
  });

  it('一层的页：页面读得懂，每组的数和树上对得上；没有的号说不在了', () => {
    const trunk = read.trunks[0]!;
    const page = branch(answerKnowledge('GET', '/v1/knowledge/branch', new URLSearchParams(`id=${trunk.id}&rows=200`))!.body)!;
    expect(page.node.name).toBe(trunk.name);
    expect(page.groups.map((group) => group.node.name)).toEqual(trunk.children.map((child) => child.name));
    expect(page.groups.reduce((sum, group) => sum + group.topics, 0)).toBe(trunk.topics);
    expect(page.groups.every((group) => group.rows.length === group.topics)).toBe(true);
    expect(answerKnowledge('GET', '/v1/knowledge/branch', new URLSearchParams('id=n9999999999'))!.status).toBe(404);
  });

  it('别的路不接', () => {
    expect(answerKnowledge('GET', '/v1/knowledge/topic')).toBeNull();
    expect(answerKnowledge('PUT', '/v1/knowledge/tree')).toBeNull();
  });
});
