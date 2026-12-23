// 文章、文件、图文、视频在列表那一行里写什么：标题、摘要、图从哪来
import { describe, expect, it } from 'vitest';
import type { Item } from '../../bridge';
import { listFacts } from './listFacts';

const photo = { kind: 'image' as const, width: 900, height: 383, thumb: 'a.webp' };

function item(over: object): Item {
  return { id: 1, lead: '正文', media: [], authorHandle: '', needsCompletion: false, ...over } as unknown as Item;
}

describe('列表那一行写什么', () => {
  it('文章：标题、摘要，图是后台给的配图（带着原图的宽高，下好之前就按它排好位置）', () => {
    const facts = listFacts(item({ article: { title: '一篇文章', summary: '讲了什么', where: null, generating: false }, media: [photo] }));
    expect(facts).toEqual({ title: '一篇文章', summary: '讲了什么', media: [photo] });
  });

  it('公众号的列表选了不放封面：标题、摘要照旧，没有图', () => {
    const facts = listFacts(item({ article: { title: '一篇文章', summary: '讲了什么', where: null, generating: false }, media: [photo] }), false);
    expect(facts).toEqual({ title: '一篇文章', summary: '讲了什么', media: [] });
  });

  it('文件：文件名、摘要，没有图', () => {
    expect(listFacts(item({ file: { name: '报告.pdf', ext: 'PDF', size: '1 MB', pages: 3, summary: '一句话' } })))
      .toEqual({ title: '报告.pdf', summary: '一句话', media: [] });
  });

  it('图文、视频（一起搜的结果里）：标题和封面，封面当一张图；视频的写成视频，正中有播放标记', () => {
    const cover = { src: 'c.webp', width: 1080, height: 1440 };
    const shown = { width: 1080, height: 1440, thumb: 'c.webp' };
    expect(listFacts(item({ note: { title: '一篇笔记', cover, count: 3, likes: null, video: null } })))
      .toEqual({ title: '一篇笔记', summary: '', media: [{ kind: 'image', ...shown }] });
    expect(listFacts(item({ note: { title: '一篇笔记', cover, count: 1, likes: null, video: { duration: '0:15' } } })).media)
      .toEqual([{ kind: 'video', ...shown }]);
    expect(listFacts(item({ video: { title: '一个视频', cover, duration: '1:00', file: null } })))
      .toEqual({ title: '一个视频', summary: '', media: [{ kind: 'video', ...shown }] });
  });

  it('没写标题的图文写正文，没有封面的不放图（防：一起搜的结果里多出一行空白）', () => {
    expect(listFacts(item({ lead: '一句正文', note: { title: '', cover: null, count: 1, likes: null, video: null } })))
      .toEqual({ title: '一句正文', summary: '', media: [] });
  });
});
