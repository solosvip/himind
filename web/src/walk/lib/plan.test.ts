import { describe, expect, it } from 'vitest';
import type { Letter } from '../../strands';
import { kbPage } from '../../nav';
import { nameMoves, walkable, wayOf, type Names } from './plan';

const word = (text: string, x: number): Letter[] =>
  [...text].map((one, i) => ({ text: one, x: x + i * 20, y: 100, size: 20, turn: 0, drop: 0, font: (size) => `${size}px serif`, color: 'black', alpha: 1 }));
const page = (...entries: [string, Letter[]][]): Names => new Map(entries);

describe('走进去还是走回来', () => {
  it('要去的那一处就在眼前：从它那儿往外散开，新的长出来', () => {
    const way = wayOf([100, 100], null);
    expect(way.enter).toBe('grow');
    expect(way.away!(100, 100)).toEqual([100, 100]);
    expect(way.away!(200, 100)[0]).toBeGreaterThan(200);
  });
  it('走之前那一处在要到的页上：新的从外面往它那儿聚拢（防：返回也像往里走，分不出方向）', () => {
    expect(wayOf(null, [10, 10]).enter).toBe('away');
  });
  it('两边都对不上（从侧栏跳到别处）：淡换', () => {
    expect(wayOf(null, null)).toEqual({ enter: 'fade' });
  });
});

describe('名字怎么飞', () => {
  const way = wayOf([0, 0], null);
  it('两页都有的飞过去；只在一页上的淡出、淡进（防：名字凭空消失、突然冒出来）', () => {
    const moves = nameMoves(page(['a', word('咖啡', 10)], ['b', word('器具', 90)]), page(['a', word('咖啡', 300)], ['c', word('豆子', 500)]), way);
    expect(moves).toHaveLength(3);
    const [flown, gone, come] = moves;
    expect([flown![0][0]!.x, flown![1][0]!.x, flown![1][0]!.alpha]).toEqual([10, 300, 1]);
    expect(gone![1][0]!.alpha).toBe(0);
    expect(gone![1][0]!.x).toBeGreaterThan(90);
    // 往外挪的名字字距不变（防：一个字一个字被推开）
    expect(gone![1][1]!.x - gone![1][0]!.x).toBe(20);
    expect([come![0][0]!.alpha, come![0][0]!.x, come![1][0]!.x]).toEqual([0, 500, 500]);
  });
  it('同一个号两页字数不一样（一页缩短了写）：旧的淡出、新的淡进，不硬对', () => {
    const moves = nameMoves(page(['a', word('阳台种花', 0)]), page(['a', word('阳台', 0)]), way);
    expect(moves.map(([from, to]) => [from.length, to.length, from[0]!.alpha, to[0]!.alpha])).toEqual([[4, 4, 1, 0], [2, 2, 0, 1]]);
  });
});

describe('哪几种页走得过去', () => {
  // 用现成的造页函数：知识库的来源名是什么以导航为准，不在这里另写一份
  const kb = (...path: string[]) => kbPage(path);
  it('整棵树、一处、主题走；待归类、最近更新、列表、条目和知识库外面的直接换（防：旧画在新页上多盖半秒多）', () => {
    expect([kb(), kb('node', 'n1'), kb('topic', 'n2')].every(walkable)).toBe(true);
    expect([kb('waiting'), kb('recent'), kb('direction', 'd1'), kb('entry', 'e1'), { source: 'x', path: [] }].some(walkable)).toBe(false);
  });
});
