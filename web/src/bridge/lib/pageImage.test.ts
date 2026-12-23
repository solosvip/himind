import { describe, expect, it } from 'vitest';
import { pageImageFile } from './pageImage';

const page = (id: number, rest: string) => `himind://page/${id}/${encodeURIComponent('图片')}/${rest}`;

describe('原版里的图在窗口里读哪一张', () => {
  it('这一篇原版里存下的图：换成资料库里同一张（防：看大图、存原尺寸图片拿不到图）', () => {
    expect(pageImageFile(12, page(12, '3.webp'))).toBe('himind://files/item/12/3.webp');
    expect(pageImageFile(12, page(12, '10.webp'))).toBe('himind://files/item/12/10.webp');
  });

  it('不是这一篇原版里存下的图一律不认（防：原版里漏网的地址冒充图，让外框去存别处的文件）', () => {
    for (const src of [
      page(13, '3.webp'),
      page(12, '0.webp'),
      page(12, '3.png'),
      page(12, 'a.webp'),
      page(12, '3.webp?v=1'),
      page(12, '3.webp#x'),
      page(12, '../13/3.webp'),
      page(12, 'sub/3.webp'),
      `himind://page/12/${encodeURIComponent('原版.html')}`,
      'himind://files/item/12/3.webp',
      'himind://page:80/12/' + encodeURIComponent('图片') + '/3.webp',
      'https://mmbiz.qpic.cn/x/3.webp',
      'not a url',
    ]) {
      expect(pageImageFile(12, src)).toBeNull();
    }
  });

  it('编号不对不认', () => {
    expect(pageImageFile(0, page(0, '3.webp'))).toBeNull();
    expect(pageImageFile(-1, page(-1, '3.webp'))).toBeNull();
  });
});
