import { describe, expect, it } from 'vitest';
import { POINTS } from '../../strands';
import { dropPath } from './dropPath';

const points = (path: number[]) => Array.from({ length: path.length / 2 }, (_, i) => [path[i * 2]!, path[i * 2 + 1]!] as const);

describe('最近更新那根线的形状', () => {
  it('从那一条出来，沿栏边往下，停在土里那一点上', () => {
    const way = points(dropPath([1080, 100], 1068, [400, 800]));
    expect(way).toHaveLength(POINTS);
    expect(way[0]).toEqual([1080, 100]);
    // 一出来就往左走，不先往右拱
    expect(way[1]![0]).toBeLessThan(1080);
    expect(way.at(-1)).toEqual([400, 800]);
    // 前一大半贴着栏边，不横穿整棵树
    for (const [x] of way.slice(1, 8)) expect(x).toBeGreaterThan(980);
  });

  it('起点比土还低时也落得下去，不绕回头顶', () => {
    const way = points(dropPath([1080, 760], 1068, [400, 800]));
    expect(way.at(-1)).toEqual([400, 800]);
    expect(Math.min(...way.map(([, y]) => y))).toBeGreaterThan(690);
  });
});
