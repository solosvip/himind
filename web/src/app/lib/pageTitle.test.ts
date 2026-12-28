import { describe, expect, it } from 'vitest';
import { kbPage, promptsPage } from '../../nav';
import { crumbed } from './KnowledgeCrumbs';
import { pageTitle } from './pageTitle';

it('「返回 …」里写得出提示词那一页的名字', () => {
  expect(pageTitle(promptsPage())).toBe('提示词');
});

describe('知识库几页的标题', () => {
  it('在知识库里找到的：写着找的是哪一句，和搜索结果页一个写法（防：都写成「知识树」，不知道在哪）', () => {
    expect(pageTitle(kbPage(['find', '手冲发酸']))).toBe('搜索「手冲发酸」');
    expect(pageTitle(kbPage(['waiting']))).toBe('待归类');
  });

  it('路径那一行只给走得进几层的页；搜的那句话不当成一层', () => {
    expect([['find', '手冲发酸'], ['list', 'd1'], ['waiting'], []].map(crumbed)).toEqual([false, false, false, false]);
    expect([['node', 'n1'], ['topic', 'n2'], ['entry', 'e1']].map(crumbed)).toEqual([true, true, true]);
  });
});
