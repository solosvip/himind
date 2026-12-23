import { describe, expect, it } from 'vitest';
import type { DetailMedium, Post } from '../../bridge';
import { articleMedia, imagesIn, imagesOf, saveName, stepTo, zoomFrom } from './viewerModel';

const medium = (over: Partial<DetailMedium>): DetailMedium => ({
  kind: 'image',
  width: 1200,
  height: 800,
  src: 'himind://files/item/7/1.webp?v=1',
  state: 'done',
  error: null,
  link: null,
  video: null,
  file: null,
  ...over,
});

const post = (media: DetailMedium[]): Post => ({
  id: '1',
  url: 'https://x.com/amu_tools/status/1',
  authorHandle: 'amu_tools',
  authorName: '工具箱阿木',
  avatar: null,
  text: '',
  publishedAt: new Date(2026, 9, 22, 23, 50),
  stats: null,
  media,
  quote: null,
  article: null,
});

describe('一条推文里哪几张能看大图', () => {
  it('只要下好了的图片和动图：视频、没下好的、没下成的都不进来，排第几对得上；动图记着是动图（待定第 42 张）', () => {
    // 防：点第三张打开的是第二张；点视频封面进了看大图而不是去 X 上看；动图在看大图里成了一张静的图
    const { images, at } = imagesOf(
      post([
        medium({ src: 'himind://files/item/7/1.webp' }),
        medium({ kind: 'video', src: 'himind://files/item/7/2.webp', link: 'https://x.com/v' }),
        medium({ src: 'himind://files/item/7/3.webp' }),
        medium({ state: 'pending', src: null }),
        medium({ kind: 'clip', src: 'himind://files/item/7/5.mp4' }),
        medium({ state: 'failed', src: null, error: '404' }),
      ]),
    );
    expect(at).toEqual([0, 2, 4]);
    expect(images.map((one) => one.src)).toEqual(['himind://files/item/7/1.webp', 'himind://files/item/7/3.webp', 'himind://files/item/7/5.mp4']);
    expect(images.map((one) => one.clip ?? false)).toEqual([false, false, true]);
    expect(images.map((one) => one.name)).toEqual(['@amu_tools 2026-10-22 1', '@amu_tools 2026-10-22 2', '@amu_tools 2026-10-22 3']);
  });

  it('不下载、从原网站看的图也能看大图，记着是原网站的（存不了原尺寸）；原网站拿不到了的也进来、没有地址，翻到它是替换图（媒体下载第 01 张，规格故事 20）', () => {
    const { images, at } = imagesOf(
      post([
        medium({ state: 'remote', src: 'https://pbs.twimg.com/media/a.jpg?name=orig' }),
        medium({ state: 'gone', src: null, error: '原网站上已没有此文件（404）' }),
        medium({ src: 'himind://files/item/7/3.webp' }),
      ]),
    );
    // 防：点了拿不到的那张没反应、翻图时跳过它，看着像少了一张
    expect(at).toEqual([0, 1, 2]);
    expect(images.map((one) => [one.src, one.remote])).toEqual([
      ['https://pbs.twimg.com/media/a.jpg?name=orig', true],
      [null, false],
      ['himind://files/item/7/3.webp', false],
    ]);
  });
});

describe('长文里的图（待定第 42 张）', () => {
  it('封面在前，正文里的插图照出现的先后排；视频不进看大图，名字一路往下数', () => {
    // 防：点长文里的第二张插图打开的是封面；翻图时插图的顺序和正文对不上
    const cover = medium({ src: 'himind://files/item/7/c.webp' });
    const first = medium({ src: 'himind://files/item/7/a.webp' });
    const video = medium({ kind: 'video', src: 'himind://files/item/7/v.webp', link: 'https://x.com/v' });
    const second = medium({ src: 'himind://files/item/7/b.webp' });
    const media = articleMedia({
      title: '长文',
      cover,
      blocks: [{ kind: 'paragraph', text: '一段' }, { kind: 'media', medium: first }, { kind: 'media', medium: video }, { kind: 'media', medium: second }],
    });
    expect(media).toEqual([cover, first, video, second]);
    const { images, at } = imagesIn(media, 'amu_tools', new Date(2026, 9, 22));
    expect(at).toEqual([0, 1, 3]);
    expect(images.map((one) => one.name)).toEqual(['@amu_tools 2026-10-22 1', '@amu_tools 2026-10-22 2', '@amu_tools 2026-10-22 3']);
  });

  it('没有封面：从第一张插图排起', () => {
    const only = medium({});
    expect(articleMedia({ title: '长文', cover: null, blocks: [{ kind: 'media', medium: only }] })).toEqual([only]);
  });
});

describe('存出来叫什么', () => {
  it('@账号 发布日期 第几张；只有一张不写第几张；不知道日期、账号的不写', () => {
    const day = new Date(2026, 0, 5, 9, 0);
    expect(saveName('amu', day, 2, 3)).toBe('@amu 2026-01-05 2');
    expect(saveName('amu', day, 1, 1)).toBe('@amu 2026-01-05');
    expect(saveName('amu', null, 1, 1)).toBe('@amu');
    expect(saveName('', null, 3, 4)).toBe('图片 3');
  });
});

describe('左右翻', () => {
  it('到头停住，不绕回', () => {
    // 防：最后一张再往后翻跳回第一张（照工单：到头停住）
    expect(stepTo(0, 1, 3)).toBe(1);
    expect(stepTo(2, 1, 3)).toBeNull();
    expect(stepTo(0, -1, 3)).toBeNull();
    expect(stepTo(1, -1, 3)).toBe(0);
    expect(stepTo(0, 1, 1)).toBeNull();
  });
});

describe('从缩略图放大出来', () => {
  it('开头那一帧挪到缩略图正中、缩成它那么宽', () => {
    const from = { left: 100, top: 200, width: 300, height: 200 };
    const to = { left: 400, top: 100, width: 600, height: 400 };
    expect(zoomFrom(from, to)).toBe('translate(-450px, 0px) scale(0.5)');
  });
});
