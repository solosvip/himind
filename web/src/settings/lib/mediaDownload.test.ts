import { describe, expect, it } from 'vitest';
import { changedChoice, downloadingChoice, downloadsImages, kindsText, sourceNote, ticking } from './mediaDownload';

const sources = [
  { id: 'x', images: true, videos: true },
  { id: 'podcast', images: true, videos: false },
  { id: 'douyin', images: false, videos: false },
];
const on = (images: string[], videos: string[], enabled = true) => ({ enabled, images, videos });

describe('下载媒体（媒体下载第 01 张；图片、视频分开勾是待定第 59 张）', () => {
  it('总开关开着、图片勾着、这个来源能下图片，才算在下图片（防：关着下载，或者只下视频，还让人调图片清晰度）', () => {
    const images = (mediaDownload: ReturnType<typeof on>) => downloadsImages({ mediaDownload, mediaSources: sources });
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

  it('问的是哪几样：「图片」「视频」「图片和视频」', () => {
    expect([on(['x'], ['x']), on(['x'], []), on([], ['x'])].map(kindsText)).toEqual(['图片和视频', '图片', '视频']);
  });
});
