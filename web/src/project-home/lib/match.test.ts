import { describe, expect, test } from 'vitest';
import { createFinder, indexWords, termsOf, type Words } from './match';

const BLANK: Words = {
  name: [], line: [], tags: [], aliases: [], owner: ['example'], category: [], language: [],
  abilities: [], scenes: [], usage: [], topics: [], description: [], about: [],
};
const PROJECTS: Partial<Words>[] = [
  { name: ['auto-subs'], line: ['给视频自动加字幕'], tags: ['字幕', '视频'] },
  { name: ['clip-kit'], line: ['本地剪辑视频'], about: ['按时间线拼接片段，导出成 MP4。'] },
  { name: ['yt-dlp'], line: ['下载网络音视频的命令行工具'], language: ['Python'] },
  { name: ['ripgrep'], line: ['飞快地搜索文件内容'], language: ['Rust'], scenes: ['找一段代码在哪', '在日志里翻报错'] },
  { name: ['notes'], line: ['写笔记'] },
];
const find = createFinder(PROJECTS.map((words, i) => indexWords(i + 1, { ...BLANK, ...words })));
const names = (said: string, strong: boolean) =>
  [...find(said)!].filter(([, hit]) => hit.strong === strong).sort((a, b) => b[1].score - a[1].score).map(([id]) => PROJECTS[id - 1]!.name![0]);

describe('用大白话找项目（GitHub这条线第 11 张）', () => {
  test('两个词都对上的是对得上的，只沾一个的另放一堆，不相干的都不在', () => {
    expect(names('视频 字幕', true)).toEqual(['auto-subs']);
    expect(names('视频 字幕', false)).toContain('clip-kit');
    expect([...find('视频 字幕')!.keys()]).not.toContain(5);
  });

  test('虚词拿掉再比：「那个给视频加字幕的」；单打一个虚字不搜，单打一个实字能搜', () => {
    expect(termsOf('那个给视频加字幕的').map((term) => term.text)).toEqual(['视频加字幕']);
    expect(names('那个给视频加字幕的', true)).toEqual(['auto-subs']);
    expect(find('的')).toBeNull();
    expect(names('写', true)).toEqual(['notes']);
  });

  test('大小写、全角、少打连字符都找得到；名字整个就是它的排最前', () => {
    for (const said of ['ytdlp', 'YT-DLP', 'ｙｔ－ｄｌｐ']) expect(names(said, true)).toEqual(['yt-dlp']);
    const twins = createFinder([indexWords(1, { ...BLANK, name: ['zed-themes'] }), indexWords(2, { ...BLANK, name: ['zed'] })])('zed')!;
    expect(twins.get(2)!.score).toBeGreaterThan(twins.get(1)!.score);
  });

  test('墙上看不出来的写明对上了哪里、取对上的那一条；名字和那句话里就有的不写', () => {
    expect(find('rust')!.get(4)!.where).toEqual({ label: '语言', text: 'Rust' });
    expect(find('日志')!.get(4)!.where).toEqual({ label: '场景', text: '在日志里翻报错' });
    expect(find('字幕')!.get(1)).toMatchObject({ where: null, pieces: ['字幕'] });
  });

  test('有一个词谁都对不上：照剩下的找；全都对不上是一个都没有，不是不筛（防：打一串乱字，整面墙都还在）', () => {
    expect(names('字幕 天文望远镜', true)).toEqual(['auto-subs']);
    expect(find('天文望远镜')!.size).toBe(0);
  });
});
