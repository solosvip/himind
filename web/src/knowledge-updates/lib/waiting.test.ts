import { describe, expect, it } from 'vitest';
import type { WaitingCell } from '../../bridge';
import { bend, converge, grouped, keep, pagesIn, paired, type Done } from './waiting';

const cell = (id: string, sources = 1, name = id, trunk: string | null = null): WaitingCell => ({
  id,
  name,
  why: '现有主题里没有合适的',
  addedAt: '2026-01-01T00:00:00Z',
  sources: Array.from({ length: sources }, (_, i) => ({ key: `${id}-${i}` }) as unknown as WaitingCell['sources'][number]),
  claims: [],
  near: [],
  trunk,
});
const done = (...ids: string[]): Map<string, Done> => new Map(ids.map((id) => [id, { text: '不归类', turn: 't', gone: true }]));
const ids = (rows: readonly WaitingCell[]) => rows.map((row) => row.id);

describe('待归类：办过的留在原处', () => {
  it('办过的那一项后台不给了，还在原来的位置', () => {
    const before = [cell('a'), cell('b'), cell('c')];
    expect(ids(keep(before, [cell('a'), cell('c')], done('b')))).toEqual(['a', 'b', 'c']);
  });

  it('没办过、后台不给了的拿掉', () => {
    expect(ids(keep([cell('a'), cell('b')], [cell('b')], done()))).toEqual(['b']);
  });

  it('新来的插在它前面那一项后面，排头的放最前', () => {
    expect(ids(keep([cell('a'), cell('b')], [cell('n'), cell('a'), cell('m'), cell('b')], done()))).toEqual(['n', 'a', 'm', 'b']);
  });

  it('后台给的新内容换掉旧的；办过的照办的时候留着（防：主干一点头，这一项换成没有主干的，跳到别的组里去）', () => {
    const was = [cell('a', 1, '旧名字', 'w1')], now = [cell('a', 1, '新名字')];
    expect(keep(was, now, done())).toEqual(now);
    expect(keep(was, now, done('a'))).toEqual(was);
  });

  it('再算一回结果不变', () => {
    const once = keep([cell('a'), cell('b')], [cell('a')], done('b'));
    expect(ids(keep(once, [cell('a')], done('b')))).toEqual(ids(once));
  });
});

describe('待归类：分组和收拢', () => {
  it('三条以上收藏的归「可以新建主题」，空的组不写', () => {
    expect(grouped([cell('a', 3), cell('b', 1), cell('c', 4)]).map((group) => [group.name, ids(group.rows)])).toEqual([
      ['可以新建主题', ['a', 'c']],
      ['收藏还不够', ['b']],
    ]);
    expect(grouped([cell('b', 2)]).map((group) => group.name)).toEqual(['收藏还不够']);
  });

  it('等着新主干的排最前，条数够了也在那里（防：头一回拆完，该点头的主干写在「收藏还不够」里，不知道要做什么）', () => {
    expect(grouped([cell('a', 3), cell('b', 1, 'b', 'w1'), cell('c', 4, 'c', 'w1'), cell('d')]).map((group) => [group.name, ids(group.rows)])).toEqual([
      ['确认主干', ['b', 'c']],
      ['可以新建主题', ['a']],
      ['收藏还不够', ['d']],
    ]);
  });

  it('叶子在头尾两条来源的正中', () => {
    expect(converge(3, { row: 72, gap: 16, head: 20 })).toEqual({ from: [10, 98, 186], leaf: 98 });
    expect(converge(1, { row: 72, gap: 16, head: 20 })).toEqual({ from: [10], leaf: 10 });
  });

  it('线开头一小段、末尾一段是直的，弯在中间（防：一路弯到叶子根上）', () => {
    expect(bend(0, 10, 100, 90)).toBe('M0 10H6C32.67 10 59.33 90 86 90H100');
  });
});

describe('待归类：放不下的几摞、可能是同一样的一对', () => {
  const page = (id: string, below = 0) => ({ id, name: id, line: null, items: 1, below, path: null });

  it('一摞几页，连归在它们下面的一起数（防：写着放了 2 页，其实带走 5 页）', () => {
    expect([pagesIn({ pages: [page('a')] }), pagesIn({ pages: [page('a', 3), page('b')] })]).toEqual([1, 5]);
  });

  it('一对拿两页的号合起来认；名单里换了先后、来了新的一对，办过的那一对还留在原处', () => {
    const [ab, bc] = paired([{ pages: [page('a'), page('b')], why: '' }, { pages: [page('b'), page('c')], why: '' }]);
    expect([ab!.id, bc!.id]).toEqual(['a+b', 'b+c']);
    const done = new Map([['a+b', { text: '已合成一页', turn: 'r1', gone: false }]]);
    expect(keep([ab!, bc!], [bc!], done).map((one) => one.id)).toEqual(['a+b', 'b+c']);
  });
});
