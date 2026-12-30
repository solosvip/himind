import { expect, test } from 'vitest';
import type { SourceItem } from '../../bridge';
import { sourceNames, tellApart } from './sourceNames';

const item = (key: string, author: string, title: string, source = 'x') => ({ key, author, title, source }) as SourceItem;
const names = (...items: SourceItem[]) => [...sourceNames(items).values()].map(({ name, title }) => (title ? `${name}｜${title}` : name));

test('一人一条的写作者；同一个人的几条，下面再写标题（防：几行一模一样，不知道是哪条）', () => {
  expect(names(item('1', '阿木', '闷蒸要不要做'), item('2', '小林', '水温怎么定'))).toEqual(['阿木', '小林']);
  expect(names(item('1', '阿木', '闷蒸要不要做'), item('2', '小林', '水温怎么定'), item('3', '阿木', '粉水比'))).toEqual([
    '阿木｜闷蒸要不要做', '小林', '阿木｜粉水比',
  ]);
});

test('没写作者的写标题，标题也没有的才写平台（防：拖进来的几份文件都只写「文件」）', () => {
  expect(names(item('1', '', '烘豆记录', 'file'), item('2', '', '杯测表', 'file'), item('3', '阿木', '闷蒸'))).toEqual(['烘豆记录', '杯测表', '阿木']);
  expect(names(item('1', '', '', 'file'))).toEqual(['文件']);
});

test('标题开头一样的，从不一样的地方写起；一样得不多的、一字不差的照原样', () => {
  expect(tellApart(['手冲笔记合集：三月', '手冲笔记合集：四月', '杯测表'])).toEqual(['手冲…三月', '手冲…四月', '杯测表']);
  expect(tellApart(['手冲笔记：三月', '手冲笔记：四月'])).toEqual(['手冲笔记：三月', '手冲笔记：四月']);
  expect(tellApart(['手冲笔记：三月', '手冲笔记：三月'])).toEqual(['手冲笔记：三月', '手冲笔记：三月']);
  expect(tellApart(['手冲笔记：三月', '手冲笔记：三月（补）'])).toEqual(['手冲笔记：三月', '手冲…（补）']);
  expect(tellApart(['Brewing notes 2024', 'Brewing notes 2025'])).toEqual(['Brew…2024', 'Brew…2025']);
});
