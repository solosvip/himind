import { describe, expect, it } from 'vitest';
import { clockText, sizeText } from './fakeMedia';

describe('拖进来的文件写多大、多长', () => {
  it('大小按 1000 进位（和访达一样），最小写 1 KB', () => {
    expect(sizeText(12)).toBe('1 KB');
    expect(sizeText(18_400)).toBe('18 KB');
    expect(sizeText(96_000_000)).toBe('96 MB');
    expect(sizeText(2_100_000_000)).toBe('2.1 GB');
  });
  it('时长不到一小时写「分:秒」，过一小时写「时:分:秒」', () => {
    expect(clockText(151)).toBe('2:31');
    expect(clockText(4360)).toBe('1:12:40');
    expect(clockText(59.6)).toBe('1:00');
  });
});
