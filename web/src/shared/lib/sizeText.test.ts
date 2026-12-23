import { describe, expect, it } from 'vitest';
import { sizeText } from './sizeText';

describe('大小的写法', () => {
  it('和访达一样按 1000 进位，不到 10 的留一位小数', () => {
    // 防：按 1024 算，和访达「显示简介」对不上
    expect(sizeText(1_620_000_000)).toBe('1.6 GB');
    expect(sizeText(214_000_000)).toBe('214 MB');
    expect(sizeText(2_000_000)).toBe('2 MB');
    expect(sizeText(85_400)).toBe('85 KB');
    expect(sizeText(999)).toBe('不到 1 KB');
    expect(sizeText(0)).toBe('0 KB');
  });
});
