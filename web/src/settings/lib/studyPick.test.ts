import { describe, expect, it } from 'vitest';
import type { Category, StudyOlder } from '../../bridge';
import { categoryChoices, stillThere, toggled } from './studyPick';

const category = (id: number, name: string, parent: number | null = null) => ({ id, name, parent, icon: null, note: null, count: 0 }) as unknown as Category;
const list = [category(1, '做饭'), category(2, '咖啡', 1), category(3, '读书')];
const older: StudyOlder = { count: 9, sources: [{ id: 'x', count: 9 }], categories: [{ id: 1, count: 6 }, { id: 2, count: 4 }], picked: null };

describe('读取以前的收藏：挑来源、分类', () => {
  it('只列还有没读过的分类，子分类跟在上一层后面；上一层勾着，子分类跟着算在里面', () => {
    expect(categoryChoices(older, list, []).map((one) => [one.category.name, one.count, one.under, one.within])).toEqual(
      [['做饭', 6, false, false], ['咖啡', 4, true, false]]);
    expect(categoryChoices(older, list, [1])[1]!.within).toBe(true);
  });

  it('勾上一层时，单独勾着的子分类并进来；去掉就是去掉', () => {
    expect(toggled([2, 3], 1, true, [2])).toEqual([3, 1]);
    expect(toggled([3, 1], 1, false, [2])).toEqual([3]);
  });

  it('上回挑的里头已经没有的不算（防：分类删了，打开以后一条都没有，也看不出为什么）', () => {
    expect(stillThere({ sources: ['x', 'web'], categories: [3, 1] }, older)).toEqual({ sources: ['x'], categories: [1] });
    expect(stillThere(null, older)).toEqual({ sources: [], categories: [] });
  });
});
