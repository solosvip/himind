import { expect, test } from 'vitest';
import { hintsFor } from './hints';

test('照他正看着什么给两句；几样都有时，选中的字、挑着的几条最先；没开着什么的不列', () => {
  expect(hintsFor({ page: 'X' })).toEqual([]);
  expect(hintsFor({ report: 4 })).toEqual(['用三句话概括这份报告', '还有哪几条讲到这件事']);
  expect(hintsFor({ report: 4, item: 7 })[0], '看着报告、右边又开着一条：说的是那一条').toBe('这条讲了什么');
  expect(hintsFor({ report: 4, item: 7, quote: '纸船' })[0]).toBe('这段话是什么意思');
  expect(hintsFor({ topic: 'n1' })[0]).toBe('这里最要紧的是哪几句');
  expect(hintsFor({ topic: 'n1', claim: 's1' })[0], '主题页上点着一句：说的是那一句').toBe('请核对这一句的原文');
  expect(hintsFor({ picked: [1] })).toEqual([]);
  expect(hintsFor({ edit: 12 }, 'check')[0], '停在每日检查那张单子上').toBe('这几处为什么要改');
  expect(hintsFor({ edit: 12, item: 7 }, 'check')[0], '右边又开着一条：说的是那一条').toBe('这条讲了什么');
  expect(hintsFor({ page: '尚未归类' }, 'unsorted')[0]).toBe('把没分类的归一下');
  expect(hintsFor({ page: '尚未归类', picked: [1, 2] }, 'unsorted'), '挑着几条：只说这几条').toContain('给这几条放进合适的分类');
  expect(hintsFor({ report: 4, quote: '纸船', passage: '纸船漂出港口' })[0], '选中的在报告正文里：能照着改').toBe('这里再细一点');
});
