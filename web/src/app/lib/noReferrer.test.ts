import { describe, expect, it } from 'vitest';
import page from '../../../index.html?raw';

// 窗口里显示原网站的图不带来源网址（公众号这条线第 04 张）：微信的图带了外站来源网址就回「未经允许不可引用」的占位图。
// 整页写一句，列表、详情、看大图、播放器里从原网站拿的图和视频都照它；原版那一框的网页自己另写了一句（WechatOriginal）。
describe('窗口这一页', () => {
  it('要原网站的图、视频时不带来源网址（防：公众号的封面、正文里的图变成占位图）', () => {
    expect(page).toMatch(/<meta name="referrer" content="no-referrer" \/>/);
  });
});
