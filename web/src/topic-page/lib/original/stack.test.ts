// 旁边的理由各挨着自己说的那句排（第 13 张知识库工单）。
import { expect, test } from 'vitest';
import { stack } from './stack';

test('离得开的各在自己想在的高度', () => {
  expect(stack([{ want: 100, tall: 60 }, { want: 300, tall: 60 }], 0)).toEqual([100, 300]);
});

test('挤在一起的摊开，整堆的中间对着那几句的中间，谁也不压谁（防：两条理由叠在一起看不清）', () => {
  const tops = stack([{ want: 200, tall: 60 }, { want: 210, tall: 60 }, { want: 220, tall: 60 }], 0);
  expect(tops).toEqual([150, 210, 270]);
});

test('摊开以后又碰到上面那堆的，并成一堆再摊', () => {
  const piles = [{ want: 100, tall: 80 }, { want: 190, tall: 80 }, { want: 195, tall: 80 }, { want: 200, tall: 80 }], tops = stack(piles, 0);
  tops.slice(1).forEach((top, i) => expect(top).toBeGreaterThanOrEqual(tops[i]! + piles[i]!.tall));
  expect(tops.reduce((sum, top) => sum + top, 0)).toBeCloseTo(piles.reduce((sum, one) => sum + one.want, 0));
});

test('最上面的不高过题目那一行（防：头几条理由顶出页面看不见）', () => {
  expect(stack([{ want: 20, tall: 60 }, { want: 30, tall: 60 }], 40)).toEqual([40, 100]);
});
