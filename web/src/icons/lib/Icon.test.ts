// 分类图标都放得进侧栏图标那一列（快速决策和技能第 09 张）：原来「山」宽 25、那一列只有 20，压到名字前面的空当里，看着对不齐。
// 画出来真的多宽在网页检查 subcategories 里量。
import { expect, test } from 'vitest';
import { categorySymbols } from './categorySymbols';
import { categoryFit } from './Icon';

/** DESIGN.md 的 lead-w、icon-md */
const COLUMN = 20;
const POINT = 13;

test('每一个分类图标画在侧栏里都不比图标那一列宽；本来就放得下的不缩', () => {
  const wide = Object.entries(categorySymbols).filter(([, [w]]) => (w / 100) * categoryFit(w) * POINT > COLUMN);
  expect(wide.map(([name]) => name)).toEqual([]);
  expect(categoryFit(134)).toBe(1);
});
