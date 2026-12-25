import { describe, expect, it } from 'vitest';
import { changedChoice, downloadingChoice, downloadsImages, expiryDesc, kindsText, sourceNote, stopQuestion, switchDesc, ticking } from './mediaDownload';

const sources = [
  { id: 'x', images: true, videos: true },
  { id: 'podcast', images: true, videos: false },
  { id: 'douyin', images: false, videos: false },
];
const on = (images: string[], videos: string[], enabled = true) => ({ enabled, images, videos });

describe('下载媒体（媒体下载第 01 张；图片、视频分开勾是待定第 59 张）', () => {
  it('总开关开着、图片勾着、这个来源能下图片，才算在下图片（防：关着下载，或者只下视频，还让人调图片清晰度）', () => {
    const images = (mediaDownload: ReturnType<typeof on>) => downloadsImages(mediaDownload, sources);
    expect(images(on(['x'], []))).toBe(true);
    expect(images(on(['x'], ['x'], false))).toBe(false);
    expect(images(on([], ['x']))).toBe(false);
    expect(images(on(['douyin'], []))).toBe(false);
  });

  it('勾上、去掉一个来源的一样，另一样和总开关不变（防：去掉视频的勾，图片也跟着没了）', () => {
    expect(ticking(on(['x'], ['x'], false), 'x', 'videos')).toEqual(on(['x'], [], false));
    expect(ticking(on([], ['x']), 'x', 'images')).toEqual(on(['x'], ['x']));
  });

  it('右边的小字：有一样下不了时说一声', () => {
    expect(sourceNote({ id: 'douyin', images: false, videos: false })).toBe('暂不支持');
    expect(sourceNote({ id: 'podcast', images: true, videos: false })).toBe('暂不支持视频');
    expect(sourceNote({ id: 'wechat', images: true, videos: true }), '公众号的视频能勾了（公众号这条线第 23 张），那一行不写小字').toBeNull();
    expect(sourceNote({ id: 'yt', images: false, videos: true })).toBe('暂不支持图片');
    expect(sourceNote({ id: 'x', images: true, videos: true })).toBeNull();
  });

  it('视频在线放的（YouTube，YouTube这条线第 05 张）：写「视频不下载，在线放」，不写「暂不支持」（防：以为 YouTube 不支持）', () => {
    expect(sourceNote({ id: 'youtube', images: false, videos: false, online: true })).toBe('视频不下载，在线放');
  });

  it('现在在下的：总开关关着什么都不下；下不了的那一样勾着也不算', () => {
    expect(downloadingChoice(on(['x', 'podcast', 'douyin'], ['x', 'podcast']), sources)).toEqual({ images: ['x', 'podcast'], videos: ['x'] });
    expect(downloadingChoice(on(['x'], ['x'], false), sources)).toEqual({ images: [], videos: [] });
  });

  it('改了以后哪几样开始下了、哪几样不下了（第 02 张：开了问补不补，关了问删不删；只动图片或视频时只算那一样）', () => {
    const none = { images: [], videos: [] };
    expect(changedChoice(on(['x'], ['x']), on(['x'], []), sources)).toEqual({ gained: none, lost: { images: [], videos: ['x'] } });
    expect(changedChoice(on([], ['x']), on(['x'], ['x']), sources)).toEqual({ gained: { images: ['x'], videos: [] }, lost: none });
    expect(changedChoice(on(['x'], ['x'], false), on(['x'], ['x']), sources)).toEqual({ gained: { images: ['x'], videos: ['x'] }, lost: none });
    // 防：总开关关着时勾、去勾也弹窗
    expect(changedChoice(on(['x'], ['x'], false), on([], [], false), sources)).toEqual({ gained: none, lost: none });
  });

  it('图默认就存到本机的来源（GitHub，GitHub这条线第 18 张）不看总开关，小字点名说出来；去掉勾照平常问已经下好的删不删', () => {
    const listed = [...sources, { id: 'ins', images: true, videos: true }, { id: 'github', images: true, videos: false }];
    const off = on(['x', 'ins', 'github'], ['x'], false);
    expect(downloadingChoice(off, listed)).toEqual({ images: ['ins', 'github'], videos: [] });
    expect(switchDesc(off, listed)).toBe('仅记录原地址，查看时从原网站获取；Instagram、GitHub 仍按下列选择下载');
    expect(changedChoice(off, on(['x', 'ins'], ['x'], false), listed).lost).toEqual({ images: ['github'], videos: [] });
  });

  describe('原地址几天就失效的来源（Instagram这条线第 04 张）', () => {
    const both = [...sources, { id: 'ins', images: true, videos: true }];
    const none = { images: [], videos: [] };

    it('总开关关着，勾着的照样在下，小字点名说出来（防：以为什么都不下了，或者以为 Instagram 也没下）', () => {
      const off = on(['x', 'ins'], ['x', 'ins'], false);
      expect(downloadingChoice(off, both)).toEqual({ images: ['ins'], videos: ['ins'] });
      expect(downloadsImages(off, both), '图片清晰度也管着它').toBe(true);
      expect(downloadingChoice(off, sources), '还没露出来的来源不算（防：表里看不到它，清晰度却莫名能调）').toEqual(none);
      expect(switchDesc(off, both)).toBe('仅记录原地址，查看时从原网站获取；Instagram 仍按下列选择下载');
      expect(switchDesc(on(['x'], ['x'], false), both)).toBe('仅记录原地址，查看时从原网站获取');
      expect(switchDesc(on(['x', 'ins'], []), both)).toBe('新保存的内容按下列选择下载到资料库');
    });

    it('开关总开关和它无关；去掉它的勾不问已经下好的删不删（防：点了删除，那几张图再也看不到）；又勾上照样问补不补', () => {
      const [open, shut] = [on(['x', 'ins'], ['ins']), on(['x', 'ins'], ['ins'], false)];
      expect(changedChoice(open, shut, both)).toEqual({ gained: none, lost: { images: ['x'], videos: [] } });
      expect(changedChoice(shut, on(['x'], ['ins'], false), both)).toEqual({ gained: none, lost: none });
      expect(changedChoice(on([], [], false), on(['ins'], [], false), both)).toEqual({ gained: { images: ['ins'], videos: [] }, lost: none });
    });

    it('那一行说为什么要下载，没勾的写到时候会怎样；去掉勾以前问的话说清以后存的会怎样、已下载的不动', () => {
      const texts = [on(['ins'], ['ins']), on(['ins'], []), on([], ['ins']), on(['x'], ['x'])].map((one) => expiryDesc(one, 'ins'));
      expect(texts).toEqual([
        '图片和视频的地址几天后失效，不下载则届时无法查看',
        '视频地址几天后失效，届时无法播放',
        '图片地址几天后失效，届时只能查看第一张图片',
        '图片和视频的地址几天后失效，届时只能查看第一张图片和文字',
      ]);
      expect(stopQuestion('Instagram', 'images')).toEqual({
        title: '停止下载 Instagram 的图片？',
        detail: 'Instagram 的图片地址几天后失效。停止后新保存的内容，几天后只能查看第一张图片。已下载的图片不受影响。',
      });
      expect(stopQuestion('Instagram', 'videos').detail).toBe(
        'Instagram 的视频地址几天后失效。停止后新保存的内容，几天后无法播放视频。已下载的视频不受影响。',
      );
    });
  });

  it('问的是哪几样：「图片」「视频」「图片和视频」', () => {
    expect([on(['x'], ['x']), on(['x'], []), on([], ['x'])].map(kindsText)).toEqual(['图片和视频', '图片', '视频']);
  });
});
