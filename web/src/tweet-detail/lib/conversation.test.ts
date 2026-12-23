import { describe, expect, it } from 'vitest';
import type { Comment, Post } from '../../bridge';
import { commentIds, conversation, withoutGone } from './conversation';

const post = (text: string): Post => ({
  id: text,
  url: `https://x.com/a/status/${text}`,
  authorHandle: 'a',
  authorName: 'a',
  avatar: null,
  text,
  publishedAt: null,
  stats: null,
  media: [],
  quote: null,
  article: null,
});
const said = (text: string, byAuthor: boolean, replies: Comment[] = []): Comment => ({ post: post(text), byAuthor, replies });
const texts = (groups: { post: Post }[][]) => groups.map((group) => group.map((line) => line.post.text));

describe('评论区怎么分', () => {
  it('作者补充展开，别人的收起；条数连回复一起数', () => {
    const got = conversation([said('作者补充', true), said('路人甲', false, [said('路人乙回甲', false)]), said('路人丙', false)]);
    expect(texts(got.author)).toEqual([['作者补充']]);
    expect(texts(got.others)).toEqual([['路人甲', '路人乙回甲'], ['路人丙']]);
    expect(got.total).toBe(4);
    expect(got.othersCount).toBe(3);
  });

  it('作者回了别人的问题：那一段连问题一起展开，不把回答藏起来', () => {
    // 防：作者在评论区答疑（最有用的那部分）被收在「其他人的评论」里
    const got = conversation([said('能用在 Windows 上吗', false, [said('能，下载页有', true)])]);
    expect(texts(got.author)).toEqual([['能用在 Windows 上吗', '能，下载页有']]);
    expect(got.others).toEqual([]);
  });

  it('一段里下面还有的那几条画连线，最后一条不画；回复的回复按先后排在一串里', () => {
    const got = conversation([said('甲', false, [said('乙', false, [said('丙', false)]), said('丁', false)])]);
    expect(texts(got.others)).toEqual([['甲', '乙', '丙', '丁']]);
    expect(got.others[0]!.map((line) => line.continues)).toEqual([true, true, true, false]);
  });

  it('没有评论', () => {
    expect(conversation([])).toEqual({ author: [], others: [], total: 0, othersCount: 0 });
  });
});

describe('删掉的评论（第 11 张工单）', () => {
  const all = [said('作者补充', true), said('路人甲', false, [said('作者回甲', true, [said('甲又问', false)])]), said('路人丙', false)];

  it('拿掉删掉的那几条；回它的挪到最外层，接在原来的位置（防：删一条把下面的回复一起弄没了）', () => {
    const got = withoutGone(all, new Set(['路人甲', '路人丙']));
    expect(got.map((one) => one.post.text)).toEqual(['作者补充', '作者回甲']);
    expect(got[1]!.replies.map((one) => one.post.text)).toEqual(['甲又问']);
    expect(withoutGone(all, new Set())).toEqual(all);
  });

  it('列出全部编号和不是作者本人写的（「仅保留作者本人」删的那些）', () => {
    expect(commentIds(all)).toEqual({ all: ['作者补充', '路人甲', '作者回甲', '甲又问', '路人丙'], others: ['路人甲', '甲又问', '路人丙'] });
  });
});

