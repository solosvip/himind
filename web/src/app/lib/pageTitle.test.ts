import { describe, expect, it } from 'vitest';
import { assistantPage, binPage, checkPage, editPage, editsPage, kbPage, originalPage, promptsPage, reportPage } from '../../nav';
import { crumbed } from './KnowledgeCrumbs';
import { pageTitle } from './pageTitle';

it('「返回 …」里写得出提示词那一页的名字', () => {
  expect(pageTitle(promptsPage())).toBe('提示词');
});

it('助手的几页：写过的报告，一份报告的题目，改过的一批叫什么（还没要到时写「报告」「改动」）', () => {
  const names = {
    category: () => undefined, author: () => undefined, report: (id: number) => (id === 4 ? '纸船怎么折' : undefined),
    edit: (id: number) => (id === 7 ? '整理尚未归类的' : undefined),
  };
  expect([editPage(7), editPage(8)].map((page) => pageTitle(page, names))).toEqual(['整理尚未归类的', '改动']);
  expect([checkPage(), editsPage(), binPage()].map((page) => pageTitle(page, names))).toEqual(['每日检查', '改动', '废纸篓']);
  expect([assistantPage(), reportPage(4), reportPage(5)].map((page) => pageTitle(page, names))).toEqual(['写过的报告', '纸船怎么折', '报告']);
});

describe('知识库几页的标题', () => {
  it('在知识库里找到的：写着找的是哪一句，和搜索结果页一个写法（防：都写成「知识树」，不知道在哪）', () => {
    expect(pageTitle(kbPage(['find', '手冲发酸']))).toBe('搜索「手冲发酸」');
    expect(pageTitle(kbPage(['waiting']))).toBe('待归类');
  });

  it('看一条收藏的原文：叫得出是谁的，还没要到时写「原文」（防：「返回 知识树」，其实回的是那篇原文）', () => {
    const page = originalPage('x/101', 'n1');
    expect(pageTitle(page)).toBe('原文');
    expect(pageTitle(page, { category: () => undefined, author: () => undefined, kb: (id) => (id === 'x/101' ? '豆子记录员的原文' : undefined) })).toBe('豆子记录员的原文');
    expect(crumbed(page.path)).toBe(true);
  });

  it('路径那一行只给走得进几层的页；搜的那句话不当成一层', () => {
    expect([['find', '手冲发酸'], ['list', 'd1'], ['waiting'], []].map(crumbed)).toEqual([false, false, false, false]);
    expect([['node', 'n1'], ['topic', 'n2'], ['entry', 'e1']].map(crumbed)).toEqual([true, true, true]);
  });
});
