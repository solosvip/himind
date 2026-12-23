import { describe, expect, it } from 'vitest';
import { widgetZoom } from './widgetZoom';

describe('微信小部件缩多少', () => {
  it('写死的宽度比现在的地方宽：照存的时候的宽度等比缩小（防：视频框、视频号卡片右边被切掉）', () => {
    // 真文章：存的时候 677 宽的视频播放器，himind 里地方只有 640
    expect(widgetZoom({ saved: 677, available: 640, fixed: 677 })).toBe(0.945);
    // 视频号卡片外面套着一层留白：卡片 655，写死的是里面那层的 655
    expect(widgetZoom({ saved: 655, available: 618, fixed: 655 })).toBe(0.944);
  });

  it('没有写死的宽度、写死的放得下、差不到半个像素：不动（防：本来跟着宽度排的卡片被缩小）', () => {
    expect(widgetZoom({ saved: 677, available: 640, fixed: 0 })).toBe(1);
    expect(widgetZoom({ saved: 677, available: 640, fixed: 400 })).toBe(1);
    expect(widgetZoom({ saved: 640.3, available: 640, fixed: 640.3 })).toBe(1);
  });

  it('地方比存的时候宽：不放大；量不到的数不缩', () => {
    expect(widgetZoom({ saved: 300, available: 640, fixed: 700 })).toBe(1);
    expect(widgetZoom({ saved: 0, available: 640, fixed: 677 })).toBe(1);
    expect(widgetZoom({ saved: 677, available: 0, fixed: 677 })).toBe(1);
    expect(widgetZoom({ saved: Number.NaN, available: 640, fixed: 677 })).toBe(1);
  });
});
