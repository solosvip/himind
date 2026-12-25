// 没接数据的来源在正式版里藏着（第 31 张工单，docs/adr/0007）：后台给了条数也不列、去不了；检查里的假外框说能看才露出来。
import { describe, expect, it } from 'vitest';
import type { Tallies } from '../../bridge';
import { listSource, sourceCounts } from './sourceCounts';

const tally = (source: string, total: number, trashed = 0) => ({ source, total, unread: 1, starred: 0, trashed, unsorted: 0, archived: 0 });
const tallies: Tallies = {
  sources: [tally('x', 5), tally('wechat', 3), tally('ins', 0, 2), tally('bili', 0), tally('nobody', 9)],
  categories: [{ category: 1, source: 'x', count: 2 }, { category: 1, source: 'wechat', count: 1 }],
};

describe('sourceCounts', () => {
  it('正式版：只有接上的（X、公众号）算收过，Instagram 这些后台给了条数也不列（防没接好的页面露出来）', () => {
    const counts = sourceCounts(tallies, { source: 'x', listed: 5, preview: false });
    expect([...counts.collected].sort()).toEqual(['wechat', 'x']);
    // 接上了的（哔哩哔哩）零条也带着数，只是不算收过
    expect([...counts.totals.keys()].sort()).toEqual(['bili', 'wechat', 'x']);
  });

  it('检查里（preview）：收过的都列，全扔进废纸篓了的也列，一条都没有的、名单里没有的不列', () => {
    const counts = sourceCounts(tallies, { source: 'wechat', listed: 3, preview: true });
    expect([...counts.collected].sort()).toEqual(['ins', 'wechat', 'x']);
    expect([...counts.categories]).toEqual([[1, 1]]);
  });

  it('条数还没问回来：眼前的列表有了也算收过', () => {
    expect([...sourceCounts(null, { source: 'x', listed: 1, preview: false }).collected]).toEqual(['x']);
    expect([...sourceCounts(null, { source: 'x', listed: 0, preview: false }).collected]).toEqual([]);
  });
});

describe('listSource', () => {
  const all = (source: string) => ({ source, path: [] });
  it('这一页的来源；设置里是进设置之前那一页的', () => {
    expect(listSource(all('wechat'), null, true).id).toBe('wechat');
    expect(listSource({ source: '设置', path: ['资料库'] }, all('web'), true).id).toBe('web');
  });

  it('正式版里接上的照原样（防：公众号接上了，从网址、⌘K 进去又被送回 X）', () => {
    expect(listSource(all('wechat'), null, false).id).toBe('wechat');
  });

  it('藏着的、认不得的回到 X（防正式版里从网址、⌘K 进到没接好的页面）', () => {
    expect(listSource(all('ins'), null, false).id).toBe('x');
    expect(listSource(all('nobody'), null, true).id).toBe('x');
  });
});
