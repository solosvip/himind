import { describe, expect, it, vi } from 'vitest';
import type { DetailMedium, Post, Shell } from '../../bridge';
import type { MenuEntry } from '../../parts';
import { articleImageEntries, imageEntries, postImageEntries } from './viewerMenu';
import { viewerStore } from './viewerStore';

const shell = { subscribe: () => () => {} } as unknown as Shell;
const medium = (over: Partial<DetailMedium>): DetailMedium => ({
  kind: 'image', width: 1200, height: 800, src: 'himind://files/item/7/1.webp?v=1', state: 'done', error: null, link: null, video: null, file: null, ...over,
});
const post = (media: DetailMedium[], article: Post['article'] = null): Post => ({
  id: '1', url: 'https://x.com/amu_tools/status/1', authorHandle: 'amu_tools', authorName: '工具箱阿木', avatar: null, text: '',
  publishedAt: new Date(2026, 9, 22), stats: null, media, quote: null, article,
});
const labels = (entries: readonly MenuEntry[]) => entries.map((entry) => ('label' in entry ? entry.label : `(${entry.kind})`));
const sub = (entries: readonly MenuEntry[], n: number) => {
  const entry = entries[n];
  return entry && 'submenu' in entry ? labels(entry.submenu ?? []) : [];
};

describe('详情里图上右键多的几项', () => {
  it('认不出是哪个文件的（没给收藏编号、没有文件名）：看大图、导出图片 ▸ WebP / PNG，没有下载、删除', () => {
    const entries = postImageEntries(shell, post([medium({})]), 0, null);
    expect(labels(entries)).toEqual(['查看大图', '导出图片']);
    expect(sub(entries, 1)).toEqual(['WebP', 'PNG']);
    expect(labels(postImageEntries(shell, post([medium({ file: '1.webp' })]), 0, null))).toEqual(['查看大图', '导出图片']);
  });

  it('电脑上拖进来的图（电脑上的文件第 05 张）：导出给原文件和 PNG（防：写着 WebP，点了说原图尚未载入）', () => {
    const entries = postImageEntries(shell, post([medium({ src: 'himind://files/local/7/original' })]), 0, null);
    expect(sub(entries, 1)).toEqual(['原文件', 'PNG']);
  });

  it('下好了的图（下载与导出第 03 张）：看大图、复制图内文字、导出图片、删除已下载的图片（防：下好了还写「下载」，或删不掉）', () => {
    expect(labels(postImageEntries(shell, post([medium({ file: '1.webp' })]), 0, null, 7))).toEqual(['查看大图', '复制图内文字', '导出图片', '删除已下载的图片']);
  });

  it('没下的图：看大图、复制图内文字、下载图片、导出图片（防：没下进资料库的图没法单独下）', () => {
    const remote = medium({ file: '1.jpg', state: 'remote', src: 'https://pbs.twimg.com/media/1.jpg' });
    expect(labels(postImageEntries(shell, post([remote]), 0, null, 7))).toEqual(['查看大图', '复制图内文字', '下载图片', '导出图片']);
  });

  it('动图：导出动图（导成 MP4，不出两种格式），下好的删除写「动图」', () => {
    const clip = medium({ kind: 'clip', src: 'himind://files/item/7/1.mp4', file: '1.mp4' });
    expect(labels(postImageEntries(shell, post([clip]), 0, null))).toEqual(['查看大图', '导出动图']);
    expect(labels(postImageEntries(shell, post([clip]), 0, null, 7))).toEqual(['查看大图', '导出动图', '删除已下载的动图']);
  });

  it('原网站已经拿不到了的只有看大图（防：点了存，存的是一张替换图）', () => {
    expect(labels(postImageEntries(shell, post([medium({ state: 'gone', src: null })]), 0, null))).toEqual(['查看大图']);
  });

  it('视频、在下的没有这几项（出这一条的菜单）', () => {
    const media = [medium({ kind: 'video' }), medium({ state: 'pending', src: null })];
    expect(postImageEntries(shell, post(media), 0, null)).toEqual([]);
    expect(postImageEntries(shell, post(media), 1, null)).toEqual([]);
  });

  it('看大图从点的那张开始：前面隔着视频也对得上（防：看大图打开的是别的一张）', () => {
    const one = post([medium({ kind: 'video' }), medium({}), medium({ src: 'himind://files/item/7/3.webp' })]);
    const entries = postImageEntries(shell, one, 2, null);
    const view = entries[0];
    if (!view || !('onSelect' in view)) throw new Error('没有看大图');
    vi.stubGlobal('document', { activeElement: null, body: null });  // 小测试里没有页面：打开时记焦点要用
    vi.stubGlobal('HTMLElement', class {});
    view.onSelect!();
    vi.unstubAllGlobals();
    expect(viewerStore.snapshot()?.index).toBe(1);
    expect(viewerStore.snapshot()?.images[1]?.src).toBe('himind://files/item/7/3.webp');
  });

  it('长文里的插图也有，一组图里少了它返回空', () => {
    const cover = medium({});
    const inline = medium({ src: 'himind://files/item/7/2.webp' });
    const article = { title: '长文', cover, blocks: [{ kind: 'media', medium: inline }] } as unknown as Post['article'];
    expect(labels(articleImageEntries(shell, post([], article), inline, null))).toEqual(['查看大图', '导出图片']);
    expect(articleImageEntries(shell, post([]), inline, null)).toEqual([]);
  });

  it('一组图里没有那一张是空的', () => {
    expect(imageEntries(shell, { images: [], index: 0 }, null)).toEqual([]);
  });
});
