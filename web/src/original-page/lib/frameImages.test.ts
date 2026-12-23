import { describe, expect, it } from 'vitest';
import { VIEW_MIN, viewable } from './frameImages';

const photo = { local: true, linked: false, inWidget: false, width: 600, height: 400 };

describe('原版里哪几张图能看大图', () => {
  it('正文里存下来的一张大图算', () => {
    expect(viewable(photo)).toBe(true);
    expect(viewable({ ...photo, width: VIEW_MIN, height: VIEW_MIN })).toBe(true);
  });

  it('小图标、分隔线不算（防：点一下装饰的小图也弹出大图）', () => {
    expect(viewable({ ...photo, width: 32, height: 32 })).toBe(false);
    expect(viewable({ ...photo, width: 640, height: VIEW_MIN - 1 })).toBe(false);
  });

  it('带链接的、小部件里的不算（防：本该去链接、去原文的点了却弹大图）', () => {
    expect(viewable({ ...photo, linked: true })).toBe(false);
    expect(viewable({ ...photo, inWidget: true })).toBe(false);
  });

  it('没存进资料库的不算（防：看大图里存原尺寸图片存不了）', () => {
    expect(viewable({ ...photo, local: false })).toBe(false);
  });
});
