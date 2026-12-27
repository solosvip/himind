import { describe, expect, it } from 'vitest';
import type { Detail, Post } from '../../bridge';
import { halfTranslated, hasTranslation, inChinese, mainIds, needsTranslation, partOf } from './translation';

const post = (id: string, extra: Partial<Post> = {}): Post => ({
  id,
  url: `https://x.com/a/status/${id}`,
  authorHandle: 'a',
  authorName: 'A',
  avatar: null,
  text: `text ${id}`,
  publishedAt: null,
  stats: null,
  media: [],
  quote: null,
  article: null,
  ...extra,
});

describe('详情里的翻译', () => {
  it('第一条、推文串、作者补充（连回复里的）是一组，别人的评论各自一组', () => {
    const detail: Detail = {
      id: 1,
      source: 'x',
      url: '',
      savedAt: new Date(0),
      backup: null,
      file: '',
      root: post('1'),
      thread: [post('2')],
      comments: [
        { post: post('3'), byAuthor: false, replies: [{ post: post('4'), byAuthor: true, replies: [] }] },
        { post: post('5'), byAuthor: true, replies: [] },
      ],
    };
    const main = mainIds(detail);
    // 防：作者在别人评论下面的回复没算进「点一次一起翻」
    expect([...main].sort()).toEqual(['1', '2', '4', '5']);
    expect(partOf(main, post('2'))).toBe('main');
    expect(partOf(main, post('3'))).toBe('3');
  });

  it('自己是中文、引用的是外文也出「翻译」；翻过了不再要', () => {
    const quote = post('9', { translatable: true });
    expect(needsTranslation(post('1'))).toBe(false);
    expect(needsTranslation(post('1', { quote }))).toBe(true);
    const done = post('1', { quote: { ...quote, translation: { text: '引用的译文', article: null } } });
    expect(needsTranslation(done)).toBe(false);
    expect(hasTranslation(done)).toBe(true);
    // 防：自己没译文时把自己的字换没了
    expect(inChinese(done).text).toBe('text 1');
    expect(inChinese(done).quote?.text).toBe('引用的译文');
  });

  it('翻到一半的：翻好的段先换上，还算没翻完、能接着翻', () => {
    const half = post('1', { translatable: true, translation: { text: '译文', article: null, partial: true } });
    // 防：翻到一半就写「显示原文」，剩下的再也翻不了
    expect(needsTranslation(half)).toBe(true);
    expect(halfTranslated(half)).toBe(true);
    expect(inChinese(half).text).toBe('译文');
    expect(needsTranslation(post('1', { quote: half }))).toBe(true);
    expect(halfTranslated(post('1', { translatable: true, translation: { text: '译文', article: null } }))).toBe(false);
  });

  it('长文换标题和翻过的段，代码、图那几段照原样', () => {
    const long = post('1', {
      translatable: true,
      article: {
        title: 'Title',
        cover: null,
        blocks: [
          { kind: 'paragraph', text: 'Hello' },
          { kind: 'code', text: 'let x = 1' },
          { kind: 'divider' },
        ],
      },
      translation: { text: 'text 1', article: { title: '标题', blocks: ['你好', null, null] } },
    });
    const shown = inChinese(long);
    expect(shown.article?.title).toBe('标题');
    expect(shown.article?.blocks).toEqual([{ kind: 'paragraph', text: '你好' }, { kind: 'code', text: 'let x = 1' }, { kind: 'divider' }]);
  });
});
