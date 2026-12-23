// 来源名单（搜索第 08 张）：全部来源一起搜时问后台不写来源
import { describe, expect, test } from 'vitest';
import { ALL_SOURCES, askedSource, SOURCES, sourceById } from './sourceList';

describe('全部来源', () => {
  test('问后台时：全部来源不写来源，别的照写（防：拿「全部来源」去问后台，一条都没有）', () => {
    expect(askedSource(ALL_SOURCES.id)).toBeUndefined();
    expect(askedSource('x')).toBe('x');
  });

  test('不在侧栏的来源名单里，按编号也找不到（防：侧栏多出一个「全部来源」）', () => {
    expect(SOURCES.some((one) => one.id === ALL_SOURCES.id)).toBe(false);
    expect(sourceById(ALL_SOURCES.id)).toBeUndefined();
  });
});

describe('小绿书（公众号这条线第 19 张）', () => {
  test('紧挨在公众号下面，接上了数据，和小红书一样是卡片墙，作者就是公众号（防：排到最后、照文章一行一行、作者叫「作者」）', () => {
    const at = SOURCES.findIndex((one) => one.id === 'wechat');
    const note = SOURCES[at + 1];
    expect(note).toMatchObject({ id: 'wxnote', name: '小绿书', icon: 'wxnote', look: 'gallery', live: true, authorWord: '公众号' });
    expect(sourceById('xhs')?.look).toBe(note?.look);
  });

  test('⌘K 里打拼音缩写、全拼也找得到（防：只认「小绿书」三个字）', () => {
    expect(sourceById('wxnote')?.keys.split(' ')).toEqual(expect.arrayContaining(['xls', 'xiaolvshu']));
  });
});

describe('哔哩哔哩（哔哩哔哩这条线第 02 张）', () => {
  test('侧栏里露出来了，照视频一张张卡片画（防：收下了却哪里都看不到）', () => {
    expect(sourceById('bili')).toMatchObject({ name: '哔哩哔哩', look: 'video', live: true });
  });
});
