import { afterEach, describe, expect, it, vi } from 'vitest';
import { measureLetters, pairLetters, type Letter } from './letters';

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

describe('名字怎么一个个起步', () => {
  const word = (alpha: number): Letter[] =>
    ['手', '冲'].map((text) => ({ text, x: 0, y: 0, size: 19, turn: 0, drop: 0, font: (size) => `${size}px serif`, color: 'black', alpha }));
  it('飞过去的一个接一个；只淡出、淡进的整个一起走（防：走掉的名字半路排成台阶）', () => {
    expect(pairLetters(word(1), word(1))[1]!.delay).toBeGreaterThan(0);
    expect(pairLetters(word(1), word(0)).map((pair) => pair.delay)).toEqual([0, 0]);
    expect(pairLetters(word(0), word(1)).map((pair) => pair.delay)).toEqual([0, 0]);
  });
  it('往右飞时末一个字先动（防：后面的字落在后头、和前面的叠到一起）', () => {
    const [first, last] = pairLetters(word(1), word(1).map((letter) => ({ ...letter, x: 300 })));
    expect(last!.delay).toBe(0);
    expect(first!.delay).toBeGreaterThan(0);
  });
});
