// 主题页左边那束线（第 03 张知识库工单）：从来源名字出发、到它讲到的那一面分出去、末端停在正文左边。
import { expect, test } from 'vitest';
import { POINTS } from '../../strands';
import { vineScene } from './vine';

const inks = { line: [0, 0, 0], lit: [1, 1, 1], leaf: [2, 2, 2], leafLit: [3, 3, 3] } as unknown as Parameters<typeof vineScene>[5];
const sources = [
  { key: 'a', x: 190, y: 120, site: false, facets: ['f1', 'f2'] },
  { key: 'b', x: 190, y: 146, site: false, facets: ['f2'] },
  { key: 'example.org', x: 190, y: 200, site: true, facets: ['f1', '没有的那一面'] },
];
const facets = [
  { id: 'f1', y: 320, claims: 2 },
  { id: 'f2', y: 520, claims: 9 },
];

test('每个来源讲到几面就分几根，起点在名字右边、终点停在正文左边（防：线压到字上）', () => {
  const scene = vineScene(sources, facets, 340, new Set(), null, inks);
  expect(scene.strands.map((one) => one.key).sort()).toEqual(['a|f1', 'a|f2', 'b|f2', 'example.org|f1']);
  for (const strand of scene.strands) {
    expect(strand.path).toHaveLength(POINTS * 2);
    expect(strand.path[0]).toBe(196);
    expect(strand.path[POINTS * 2 - 2]).toBe(315);
    for (let i = 0; i < POINTS; i++) expect(strand.path[i * 2]!).toBeLessThanOrEqual(315);
  }
  expect(scene.leaves.map((leaf) => [leaf.y, leaf.x])).toEqual([[320, 315], [520, 315]]);
  expect(scene.leaves[1]!.radius).toBeGreaterThan(scene.leaves[0]!.radius);
});

test('点中一句：只亮撑它的来源到那一面的那一根，画在最上面（防：一点亮一大把，看不出从哪来）', () => {
  const scene = vineScene(sources, facets, 340, new Set(['a']), 'f2', inks);
  expect(scene.strands.filter((one) => one.ink === inks.lit).map((one) => one.key)).toEqual(['a|f2']);
  expect(scene.strands.at(-1)!.key).toBe('a|f2');
});
