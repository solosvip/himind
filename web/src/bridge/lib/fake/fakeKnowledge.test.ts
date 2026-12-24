import { describe, expect, it } from 'vitest';
import { branch, tree } from '../knowledge/tree';
import { answerKnowledge, fakeTree } from './fakeKnowledge';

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

  it('换着看的两棵：八根主干三十六个分支；六十个主题带名字，三千个只给数、分下级分支', () => {
    const shape = (kind: 'big' | 'huge') => {
      const made = tree(fakeTree(kind))!;
      return { made, branches: made.trunks.flatMap((trunk) => trunk.children) };
    };
    const big = shape('big');
    expect([big.made.trunks.length, big.branches.length, big.made.totals.topics]).toEqual([8, 36, 60]);
    expect(big.branches.every((branch) => branch.topicList!.length === branch.topics)).toBe(true);
    const huge = shape('huge');
    expect([huge.made.trunks.length, huge.branches.length, huge.made.totals.topics]).toEqual([8, 36, 3000]);
    expect(huge.branches.every((branch) => branch.topicList === null && branch.children.length === 3)).toBe(true);
    expect(huge.made.river.flows.length).toBeGreaterThan(36);
  });

  it('一页三百行的那棵：走进那根主干，六十处、每处五个全列着', () => {
    const [trunk] = tree(fakeTree('long'))!.trunks;
    expect(trunk!.children).toHaveLength(60);
    expect(trunk!.topics).toBe(300);
    expect(new Set(trunk!.children.flatMap((child) => child.topicList!.map((topic) => topic.name))).size).toBe(300);
  });

  it('别的路不接', () => {
    expect(answerKnowledge('GET', '/v1/knowledge/extract')).toBeNull();
    expect(answerKnowledge('GET', '/v1/knowledge/search')).toBeNull();
    expect(answerKnowledge('PUT', '/v1/knowledge/tree')).toBeNull();
  });
});
