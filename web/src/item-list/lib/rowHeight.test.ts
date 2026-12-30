import { describe, expect, it } from 'vitest';
import type { Item } from '../../bridge';
import { estimateArticle, estimateProject, estimateTweet, type RowMetrics } from './rowHeight';

// 照 DESIGN.md 现在的数：推文栏 600、行左右 28、头像 40 + 空 12、上下各 20 加名字那一行 18、字 15/22 上面空 4
const m: RowMetrics = {
  reading: 600, rowX: 28, side: 52, fixed: 58, textGap: 4, line: 22, char: 15, linkGap: 8, link: 18, mediaGap: 12,
  noteGap: 8, noteThumb: 40, noteText: 16, snippetGap: 6, snippetPad: 8, snippetLine: 16, snippetChar: 12, projectGap: 8, projectCover: 66, foot: 36,
};
const room = 600 - 56 - 52;
const image = (width: number, height: number) => ({ kind: 'image' as const, width, height, thumb: null });

function item(over: Partial<Item>): Item {
  return {
    id: 1,
    authorHandle: 'a',
    authorName: 'A',
    avatar: null,
    lead: '一',
    media: [],
    stats: null,
    needsCompletion: false,
    savedAt: new Date(0),
    publishedAt: new Date(0),
    ...over,
  } as Item;
}

describe('estimateTweet', () => {
  it('一句话、没图：上下留白、名字那一行，加一行字', () => {
    expect(estimateTweet(item({}), 1000, m)).toBe(58 + 4 + 22);
  });

  it('接着的话最多三行、有图两行，几百行的长文和十几行的一样高（防列表又被长文撑开）', () => {
    const text = (n: number) => `第一句就是这一句\n${'字'.repeat(n)}`;
    expect(estimateTweet(item({ lead: text(20) }), 1000, m)).toBe(58 + 26 + 26);
    expect(estimateTweet(item({ lead: text(80) }), 1000, m)).toBe(58 + 26 + 4 + 3 * 22);
    expect(estimateTweet(item({ lead: text(1400) }), 1000, m)).toBe(58 + 26 + 4 + 3 * 22);
    expect(estimateTweet(item({ lead: text(1400), media: [image(1600, 900)] }), 1000, m)).toBeCloseTo(58 + 26 + 4 + 2 * 22 + 12 + (room * 9) / 16);
  });

  it('窗口窄于推文栏时照窗口宽折行（防窄窗口里估矮了）', () => {
    const lead = '字'.repeat(30);
    expect(estimateTweet(item({ lead }), 1000, m)).toBe(58 + 4 + 22);
    expect(estimateTweet(item({ lead }), 400, m)).toBe(58 + 4 + 2 * 22);
  });

  it('英文按半个字宽估（防英文推文估成两倍高）', () => {
    expect(estimateTweet(item({ lead: 'a'.repeat(58) }), 1000, m)).toBe(58 + 4 + 22);
  });

  it('有网址多一行，几个也只一行；只有网址、一个字没有的也不出错', () => {
    expect(estimateTweet(item({ lead: '看这个 https://a.com/1 https://b.com/2' }), 1000, m)).toBe(58 + 26 + 8 + 18);
    expect(estimateTweet(item({ lead: 'https://a.com/1' }), 1000, m)).toBe(58 + 8 + 18);
    expect(estimateTweet(item({ lead: '' }), 1000, m)).toBe(58);
  });

  it('配图照排法算高，图没下好也一样（防图下好时整行跳）：横图照原比例，长截图裁到方，左右滑的只算一排', () => {
    const only = (...media: ReturnType<typeof image>[]) => estimateTweet(item({ media }), 1000, m) - (58 + 26 + 12);
    expect(only(image(1600, 900))).toBeCloseTo((room * 9) / 16);
    expect(only(image(500, 2000))).toBeCloseTo(room);
    expect(only(image(0, 0))).toBeCloseTo((room * 9) / 16);
    const thirteen = only(...Array.from({ length: 13 }, () => image(1170, 2532)));
    expect(thirteen).toBeCloseTo(only(...Array.from({ length: 6 }, () => image(1170, 2532))));
    expect(thirteen).toBeLessThan(room);
  });

  it('按意思搜命中的图不在行里：配图下面多一行，有小图是小图高、只有字是一行小字（防估矮了，下面那几条往上挤）', () => {
    expect(estimateTweet(item({}), 1000, m, 'thumb')).toBe(58 + 26 + 8 + 40);
    expect(estimateTweet(item({}), 1000, m, 'text')).toBe(58 + 26 + 8 + 16);
  });

  it('互动数、标星、分类都不占高', () => {
    const more = item({ stats: { replies: 1, reposts: null, likes: 2, views: 3 }, starred: true, categories: [1, 2] });
    expect(estimateTweet(more, 1000, m)).toBe(estimateTweet(item({}), 1000, m));
  });

  it('待补全的：一句说明加「打开原帖」，不管存着的正文、配图（防补全前后估得不对，整列跳）', () => {
    const pending = item({ needsCompletion: true, lead: '字'.repeat(400), media: [image(1600, 900)] });
    expect(estimateTweet(pending, 1000, m)).toBe(58 + 26 + 8 + 18);
    // 窄窗口里说明折成两行
    expect(estimateTweet(pending, 360, m)).toBe(58 + 4 + 2 * 22 + 8 + 18);
  });

  it('搜索时露出搜到的那句（待定第 44 张）：多一两行小字，最多两行；不露时不算', () => {
    const short = item({ lead: '短的一条', snippet: '…正文中间说 Claude 很好用' });
    const plain = estimateTweet(short, 1000, m);
    expect(estimateTweet(short, 1000, m, null, true)).toBe(plain + 6 + 16);
    expect(estimateTweet(item({ lead: '短的一条', snippet: '字'.repeat(500) }), 1000, m, null, true)).toBe(plain + 6 + 2 * 16);
    expect(estimateTweet(item({ lead: '短的一条' }), 1000, m, null, true)).toBe(plain);
  });
});

// 文章、文件和推文同一副骨架（界面整理第 05 张）：标题当最要紧的那句，摘要当接着的话
describe('estimateArticle', () => {
  const cover = image(900, 383);
  const article = (title: string, summary: string, media: Item['media'] = []) =>
    item({ lead: title, media, article: { title, summary, where: null, generating: false } });

  it('一行标题、没摘要、没封面：上下留白、名字那一行，加一行字', () => {
    expect(estimateArticle(article('标题', ''), 1000, m)).toBe(58 + 26);
  });

  it('标题最多两行，摘要没图三行、有图两行（防：长标题、长摘要估成十几行，下一条先空一大截再缩回来）', () => {
    const long = '字'.repeat(500);
    expect(estimateArticle(article(long, long), 1000, m)).toBe(58 + 4 + 2 * 22 + 4 + 3 * 22);
    expect(estimateArticle(article(long, long, [cover]), 1000, m)).toBeCloseTo(58 + 4 + 2 * 22 + 4 + 2 * 22 + 12 + room / (900 / 383));
  });

  it('选了不放封面的：不算封面，摘要照没图的三行', () => {
    expect(estimateArticle(article('标题', '字'.repeat(500), [cover]), 1000, m, false)).toBe(58 + 26 + 4 + 3 * 22);
  });

  it('一起搜的结果里的视频：比方形还高的封面裁到方（防：竖的封面照原样估，高出一大截）', () => {
    const video = item({ video: { title: '一个视频', cover: { src: 'c', width: 1080, height: 1920 }, duration: null, file: null } } as Partial<Item>);
    expect(estimateArticle(video, 1000, m)).toBeCloseTo(58 + 26 + 12 + room);
  });

  it('按意思搜命中的图不在行里：图下面多一行；露出搜到的那句：多一行小字', () => {
    const plain = estimateArticle(article('标题', ''), 1000, m);
    expect(estimateArticle(article('标题', ''), 1000, m, true, 'thumb')).toBe(plain + 8 + 40);
    expect(estimateArticle({ ...article('标题', ''), snippet: '…中间说 Claude 很好用' }, 1000, m, true, null, true)).toBe(plain + 6 + 16);
  });
});

describe('estimateProject', () => {
  it('混着排的一个项目：行头下面是一张小封面那么高，简介多长都一样；搜到的那句、命中的图照样加在下面', () => {
    expect(estimateProject(item({ lead: 'tiny-lamp' }), 600, m)).toBe(58 + 8 + 66);
    expect(estimateProject(item({ lead: 'tiny-lamp', snippet: '说明书里的一句' }), 600, m, null, true)).toBe(58 + 8 + 66 + 6 + 16);
    expect(estimateProject(item({ lead: 'tiny-lamp' }), 600, m, 'thumb')).toBe(58 + 8 + 66 + 8 + 40);
  });
});
