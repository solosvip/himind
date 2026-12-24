import { describe, expect, it } from 'vitest';
import { photoName } from './photoName';

describe('图片墙上写的名字', () => {
  it('去掉后缀', () => {
    expect(photoName('海边的灯塔.jpg')).toBe('海边的灯塔');
    expect(photoName('v1.2 封面.png')).toBe('v1.2 封面');
    expect(photoName('IMG_2041.HEIC')).toBe('IMG_2041');
  });

  it('自动起的截屏名字只写「截屏」', () => {
    const mac = ['截屏2026-12-23 上午3.41.07.png', 'Screenshot 2026-12-23 at 3.41.07 PM.png', '屏幕快照 2026-12-23 03.41.07.png'];
    const shots = [...mac, 'CleanShot 2026-12-23 at 03.41.07@2x.png'];
    for (const one of shots)
      expect(photoName(one)).toBe('截屏');
  });

  it('自己改过名的照写', () => {
    expect(photoName('截屏 登录页改版.png')).toBe('截屏 登录页改版');
    expect(photoName('截图工具.png')).toBe('截图工具');
  });
});
