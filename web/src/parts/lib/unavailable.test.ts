import { describe, expect, it } from 'vitest';
import { unavailableLabel } from './unavailable';

describe('原网站拿不到时替换图上的字', () => {
  it('视频写原视频，图片和动图写原图', () => {
    expect(unavailableLabel('video')).toBe('原视频已不可访问');
    expect(unavailableLabel('image')).toBe('原图已不可访问');
    expect(unavailableLabel('clip')).toBe('原图已不可访问');
  });
});
