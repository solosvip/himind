import { describe, expect, it } from 'vitest';
import type { WaitingCell } from '../../bridge';
import { bend, converge, grouped, keep, type Done } from './waiting';

const cell = (id: string, sources = 1, name = id): WaitingCell => ({
  id,
  name,
  why: '现有主题里没有合适的',
  addedAt: '2026-01-01T00:00:00Z',
  sources: Array.from({ length: sources }, (_, i) => ({ key: `${id}-${i}` }) as unknown as WaitingCell['sources'][number]),
  claims: [],
  near: [],
  trunk: null,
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

  it('后台给的新内容换掉旧的，撤销回来的接着认得', () => {
    const [row] = keep([cell('a', 1, '旧名字')], [cell('a', 1, '新名字')], done('a'));
    expect(row!.name).toBe('新名字');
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

  it('叶子在头尾两条来源的正中', () => {
    expect(converge(3, { row: 72, gap: 16, head: 20 })).toEqual({ from: [10, 98, 186], leaf: 98 });
    expect(converge(1, { row: 72, gap: 16, head: 20 })).toEqual({ from: [10], leaf: 10 });
  });

  it('线开头一小段、末尾一段是直的，弯在中间（防：一路弯到叶子根上）', () => {
    expect(bend(0, 10, 100, 90)).toBe('M0 10H6C32.67 10 59.33 90 86 90H100');
  });
});
