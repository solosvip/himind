// Reddit 帖子详情要算的几样（Reddit这条线第 02 张）：评论一共几条、删掉以后回它的挪到哪（和后台一样）、原帖并回一篇、约几分钟读完。
import { describe, expect, test } from 'vitest';
import type { Comment, Post } from '../../bridge';
import { countComments, pruneReddit } from './redditTree';
import { bodyMarkdown, ratioText } from './redditText';

const post = (id: string): Post => ({
  id, url: '', authorHandle: 'u', authorName: 'u', avatar: null, text: id, publishedAt: null, stats: null, media: [], quote: null, article: null,
});
const c = (id: string, ...replies: Comment[]): Comment => ({ post: post(id), byAuthor: false, replies });
/** 画成「A(A1(A1a) A2) B」这样，好比 */
const shape = (comments: readonly Comment[]): string =>
  comments.map((one) => (one.replies.length ? `${one.post.id}(${shape(one.replies)})` : one.post.id)).join(' ');

describe('评论', () => {
  const tree = [c('A', c('A1', c('A1a'), c('A1b', c('A1b1'))), c('A2')), c('B', c('B1'))];

  test('连回复一共几条', () => {
    expect(countComments(tree)).toBe(8);
    expect(countComments([])).toBe(0);
  });

  test('删掉一条：回它的挪到最外层，排在它那一串后面、下一条最外层前面；回它们的照旧挂着（防：删完一跳，和后台回的不一样）', () => {
    expect(shape(pruneReddit(tree, new Set(['A1'])))).toBe('A(A2) A1a A1b(A1b1) B(B1)');
  });

  test('删掉最外层的一条：回它的就地当最外层', () => {
    expect(shape(pruneReddit(tree, new Set(['B'])))).toBe('A(A1(A1a A1b(A1b1)) A2) B1');
  });

  test('回它的也删了：再往下一层挪；什么都没删原样', () => {
    expect(shape(pruneReddit(tree, new Set(['A1', 'A1b'])))).toBe('A(A2) A1a A1b1 B(B1)');
    expect(shape(pruneReddit(tree, new Set()))).toBe(shape(tree));
  });
});

describe('原帖', () => {
  test('一段段并回一篇，空段跳过', () => {
    const block = (text: string) => ({ kind: 'markdown' as const, text });
    const article = { title: 't', cover: null, blocks: [block('One'), block(' '), block('- a\n- b')] };
    expect(bodyMarkdown(article)).toBe('One\n\n- a\n- b');
    expect(bodyMarkdown(null)).toBe('');
  });

  test('赞同比例写整数百分比', () => {
    expect(ratioText(0.95)).toBe('95%');
    expect(ratioText(1)).toBe('100%');
  });
});
