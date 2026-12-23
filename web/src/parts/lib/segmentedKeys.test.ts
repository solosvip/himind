import { describe, expect, it } from 'vitest';
import { keyStep, tabStop, type SegmentedOption } from './segmentedKeys';

const options = (...disabled: string[]): SegmentedOption<string>[] =>
  ['文字', '图片', '视频', '全部'].map((value) => ({ value, label: value, disabled: disabled.includes(value) }));

describe('分段切换的键盘', () => {
  it('Tab 停在选中的那格；它用不上（或者没选中哪格）就停在第一个能选的，防第一格灰着时键盘进不来', () => {
    expect(tabStop(options(), '视频')).toBe(2);
    expect(tabStop(options('文字'), '文字')).toBe(1);
    expect(tabStop(options('文字', '图片'), '没有这格')).toBe(2);
    expect(tabStop(options('文字', '图片', '视频', '全部'), '文字')).toBe(-1);
  });

  it('←→ 跳过用不上的那几格，到头停住；Home、End 到第一个、最后一个能选的', () => {
    const some = options('图片', '视频');
    expect(keyStep(some, '文字', 'ArrowRight')).toBe(3);
    expect(keyStep(some, '全部', 'ArrowLeft')).toBe(0);
    expect(keyStep(some, '全部', 'ArrowRight')).toBe(3);
    expect(keyStep(some, '文字', 'ArrowUp')).toBe(0);
    expect(keyStep(options('文字'), '视频', 'Home')).toBe(1);
    expect(keyStep(options('全部'), '文字', 'End')).toBe(2);
  });

  it('只有一格能选：怎么按都在它上面；别的键、一格都不能选不管', () => {
    const one = options('图片', '视频', '全部');
    expect(keyStep(one, '文字', 'ArrowRight')).toBe(0);
    expect(keyStep(one, '文字', 'End')).toBe(0);
    expect(keyStep(one, '文字', 'Enter')).toBeUndefined();
    expect(keyStep(options('文字', '图片', '视频', '全部'), '文字', 'ArrowRight')).toBeUndefined();
  });
});
