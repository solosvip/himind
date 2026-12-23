// 评论区「全部翻译」几条一组（translateGroups.ts）：防一组太多、一回交全部等很久才换；防一组的字太多、模型回话被截断；防照错先后。
import { describe, expect, it } from 'vitest';
import type { Detail, Post } from '../../bridge';
import { commentPosts, groups } from './translateGroups';

const post = (id: string, text = 'hi', quote: Post | null = null) => ({ id, text, quote }) as Post;

describe('全部翻译几条一组', () => {
  it('照先后，一组最多 5 条', () => {
    const posts = ['a', 'b', 'c', 'd', 'e', 'f', 'g'].map((id) => post(id));
    expect(groups(posts)).toEqual([['a', 'b', 'c', 'd', 'e'], ['f', 'g']]);
  });

  it('字多的提前分组，引用的字也算；一条就比上限长的自己一组', () => {
    const posts = [post('a', 'x'.repeat(900)), post('b', 'x'.repeat(400), post('q', 'x'.repeat(300))), post('c', 'x'.repeat(2000)), post('d')];
    expect(groups(posts)).toEqual([['a'], ['b'], ['c'], ['d']]);
  });

  it('评论区的每一条连回复，照评论区的先后', () => {
    const comment = (id: string, replies: Detail['comments'] = []) => ({ post: post(id), byAuthor: false, replies }) as Detail['comments'][number];
    const detail = { comments: [comment('a', [comment('a1', [comment('a2')])]), comment('b')] } as Detail;
    expect(commentPosts(detail).map((one) => one.id)).toEqual(['a', 'a1', 'a2', 'b']);
  });
});
