import { describe, expect, test } from 'vitest';
import type { GrownSay } from '../../bridge';
import { firstFew, planGrown, share } from './grownPlan';

const say = (id: string, over: Partial<GrownSay> = {}): GrownSay => ({
  id, text: `第 ${id} 句`, state: 'settled', topic: null, mark: 'single', waiting: null, why: null, ...over,
});
const entry = (id: string, onTree: boolean) => ({
  id, title: id, direction: { id: onTree ? 'd1' : 'd2', name: onTree ? '知识点' : '提示词', icon: 'quote', onTree },
});
const topic = (id: string, claims: number) => ({ id, name: `主题 ${id}`, claims });

describe('先列几句', () => {
  test('几个主题分着用，用不完的给别人；一个主题的全归它', () => {
    expect(share([99])).toEqual([14]);
    expect(share([30, 2])).toEqual([12, 2]);
    expect(share([30, 30, 3])).toEqual([6, 5, 3]);
  });

  test('放得下的全列；只多出一句的也列出来（防：收着一句，写它的那一行和它一样高）', () => {
    expect(share([4, 3, 2])).toEqual([4, 3, 2]);
    expect(share([15])).toEqual([15]);
    expect([firstFew(3), firstFew(5), firstFew(6)]).toEqual([3, 5, 4]);
  });

  test('主题多到一个分不到两句，全收着只写名字（防：十四个主题一个露一句，哪个都看不明白）', () => {
    expect(share([9, 9, 9, 9, 9, 9, 9])).toEqual([2, 2, 2, 2, 2, 2, 2]);
    expect(share([9, 9, 9, 9, 9, 9, 9, 9])).toEqual([0, 0, 0, 0, 0, 0, 0, 0]);
  });

  test('一个主题都没有', () => {
    expect(share([])).toEqual([]);
  });
});

describe('一条收藏拆出的东西怎么分', () => {
  test('照主题分，句数多的在前，一样多的照先写进去的；没长上去的另一段，写为什么', () => {
    const plan = planGrown({
      topics: [topic('n1', 1), topic('n2', 2), topic('n3', 1)],
      says: [
        say('c1', { topic: 'n1' }), say('c2', { topic: 'n2' }), say('c3', { topic: 'n3' }), say('c4', { topic: 'n2' }),
        say('c5', { state: 'skipped', why: '只是自家的定价' }), say('c6', { state: 'skipped' }), say('c7', { state: 'waiting', waiting: 'w1' }),
        say('c8', { state: 'pending' }), say('c9'),
      ],
      entries: [entry('e1', true), entry('e2', false)],
    });
    expect(plan.topics.map((one) => [one.id, one.says.map((each) => each.id), one.first])).toEqual([
      ['n2', ['c2', 'c4'], 2], ['n1', ['c1'], 1], ['n3', ['c3'], 1],
    ]);
    expect(plan.onTree).toBe(4);
    expect(plan.left.map((one) => [one.id, one.note, one.waiting])).toEqual([
      ['c5', '只是自家的定价', false], ['c6', '已手动移除', false], ['c7', '待归类', true], ['c8', '等待归入知识树', false], ['c9', '已从知识树移除', false],
    ]);
    expect(plan.others.map((one) => one.id)).toEqual(['e2']);
  });

  test('说法指着的主题名单里没有：算没长上去，不丢（防：标题写着九句，底下只列得出八句）', () => {
    const plan = planGrown({ topics: [], says: [say('c1', { topic: 'n9' })], entries: [] });
    expect([plan.onTree, plan.left.length]).toEqual([0, 1]);
  });
});
