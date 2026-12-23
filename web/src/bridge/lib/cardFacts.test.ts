// 后台只写一两样时，列表那一行的卡片数据照样补得出来（cardFacts.ts）
import { describe, expect, test } from 'vitest';
import { cardFacts } from './cardFacts';

describe('图文那一行', () => {
  test('没有图的动态（哔哩哔哩）记 0 张：照图文画、没有封面（防：整条读不懂，整个列表出不来）', () => {
    const facts = cardFacts({ note_count: 0 }, '只有字的动态', []);
    expect(facts?.note).toEqual({ title: '只有字的动态', cover: null, count: 0, likes: null, video: null });
  });

  test('张数不是整数、是负数的读不懂', () => {
    expect(cardFacts({ note_count: -1 }, '标题', [])).toBeUndefined();
    expect(cardFacts({ note_count: 1.5 }, '标题', [])).toBeUndefined();
  });
});
