import { afterEach, describe, expect, it, vi } from 'vitest';
import { measureLetters } from './letters';

afterEach(() => vi.unstubAllGlobals());

describe('量一个名字', () => {
  it('量完以后那一页撤掉了，字号字体还在（防：走掉的小标题忽然跟着大标题一起变大）', () => {
    const style = { fontSize: '19px', fontWeight: '600', fontFamily: 'serif', writingMode: 'horizontal-tb', opacity: '1', color: 'black' };
    const box = { left: 0, top: 0, width: 19, height: 24 };
    let left = 1;
    vi.stubGlobal('NodeFilter', { SHOW_TEXT: 4 });
    vi.stubGlobal('getComputedStyle', () => style);
    vi.stubGlobal('document', {
      createElement: () => ({ getContext: () => ({ measureText: () => ({ fontBoundingBoxAscent: 18 }) }) }),
      createTreeWalker: () => ({ currentNode: { data: '手冲' }, nextNode: () => left-- > 0 }),
      createRange: () => ({ setStart: () => {}, setEnd: () => {}, getBoundingClientRect: () => box }),
    });
    const letters = measureLetters({} as HTMLElement);
    // 撤掉的元素，现查的样式全是空的
    Object.assign(style, { fontWeight: '', fontFamily: '', color: '' });
    expect(letters.map((one) => one.text)).toEqual(['手', '冲']);
    expect(letters[0]!.font(30)).toBe('600 30px serif');
  });
});
