import { describe, expect, it } from 'vitest';
import { linkSite } from './linkSite';

const name = (url: string) => linkSite(url).name;

describe('一个网址是哪个平台的', () => {
  it('认得平台自己的域名、下级域名和短链接（防：公众号的文章写成一串域名）', () => {
    expect(linkSite('https://mp.weixin.qq.com/s/sample')).toEqual({ icon: 'wechat', name: '公众号' });
    expect(name('https://www.xiaohongshu.com/explore/1')).toBe('小红书');
    expect(name('http://xhslink.com/a/1')).toBe('小红书');
    expect(name('https://m.bilibili.com/video/1')).toBe('哔哩哔哩');
    expect(name('https://youtu.be/1')).toBe('YouTube');
  });

  it('别的写网站的域名；名字里只是带着平台那几个字的不算（防：max.com 认成 X）', () => {
    expect(linkSite('https://www.example.com/post/1')).toEqual({ icon: 'globe', name: 'example.com' });
    expect(name('https://max.com/1')).toBe('max.com');
    expect(name('https://weixin.qq.com/')).toBe('weixin.qq.com');
    expect(name('不是网址')).toBe('不是网址');
  });
});
