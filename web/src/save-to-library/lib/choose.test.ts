import { describe, expect, it } from 'vitest';
import { emptyChoice, isChecked, picked, suggest, toggle, type SaveDirection } from './choose';

const direction = (id: string, name: string, on = true): SaveDirection => ({ id, name, note: null, thing: name, icon: 'book', on, when: '' });
const directions = [direction('d1', '长到知识树'), direction('d2', '提示词'), direction('d3', '关掉的', false)];

describe('小窗里勾哪几样', () => {
  it('先照默认勾，想好了换成建议的', () => {
    const first = suggest(emptyChoice, ['d1']);
    expect(picked(first, directions)).toEqual(['d1']);
    expect(picked(suggest(first, ['d1', 'd2']), directions)).toEqual(['d1', 'd2']);
  });

  it('用户点过的不动：去掉的不会被晚到的建议勾回来，别的照建议走（防：刚取消又被勾上）', () => {
    const mine = toggle(suggest(emptyChoice, ['d1']), 'd1', false);
    const late = suggest(mine, ['d1', 'd2']);
    expect(isChecked(late, 'd1')).toBe(false);
    expect(isChecked(late, 'd2')).toBe(true);
    expect(picked(late, directions)).toEqual(['d2']);
  });

  it('关掉的方向勾着也不发', () => {
    expect(picked(suggest(emptyChoice, ['d3']), directions)).toEqual([]);
  });
});
